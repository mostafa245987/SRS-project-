const pool = require('../db/pool');
const {
  MAX_MONEY_CENTS,
  parseMoneyStringToCents,
  parseQuantityStringToHundredths,
  formatScaled2,
} = require('../utils/money');

/**
 * Phase 3B: FR-10 / FR-11 Spare Parts Flow & Order Completion (IN_SERVICE -> COMPLETED).
 * - Strict distinction: request / restock / mark-available / resume NEVER deduct stock or write USAGE.
 * - Full issue ONLY (`quantity_used`: 0 -> quantity_requested, status -> USED), single lock-time
 *   computation (does NOT call sp_use_part which has implicit COMMIT and MySQL SET bug).
 * - Consistent lock order across all write transactions:
 *   1. service_orders FOR UPDATE (with 403-before-404 active technician check for TECHNICIAN)
 *   2. service_order_items / part_usage (ORDER BY PK ASC FOR UPDATE)
 *   3. spare_parts (ORDER BY part_id ASC FOR UPDATE)
 * - Exact BigInt 10^-4 final_cost summation with single final rounding at completion.
 */

function toIsoOrNull(val) {
  if (!val) return null;
  const d = val instanceof Date ? val : new Date(val);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function formatOrderNumber(serviceOrderId, receivedAt) {
  const year = receivedAt
    ? new Date(receivedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `SO-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

async function isActivelyAssignedTechnician(conn, serviceOrderId, user) {
  if (!user.employeeId || !user.userId) return false;
  const [rows] = await conn.query(
    `SELECT ta.assignment_id
       FROM technician_assignments ta
       JOIN employees e ON e.employee_id = ta.technician_id
       JOIN users u ON u.user_id = e.user_id
      WHERE ta.service_order_id = ?
        AND ta.technician_id = ?
        AND ta.unassigned_at IS NULL
        AND e.is_active = 1
        AND e.employee_role = 'TECHNICIAN'
        AND u.user_id = ?
        AND u.is_active = 1
        AND u.role = 'TECHNICIAN'
      LIMIT 1`,
    [serviceOrderId, user.employeeId, user.userId]
  );
  return rows.length > 0;
}

function formatPartUsageDto(row, includePrice) {
  const dto = {
    partUsageId: Number(row.part_usage_id),
    serviceOrderId: Number(row.service_order_id),
    partId: Number(row.part_id),
    partNumber: row.part_number,
    partName: row.part_name,
    quantityRequested: Number(row.quantity_requested),
    quantityUsed: Number(row.quantity_used),
    status: row.status,
    currentStock: Number(row.quantity_in_stock),
    requestedAt: toIsoOrNull(row.requested_at),
    fulfilledAt: toIsoOrNull(row.fulfilled_at),
    usedAt: toIsoOrNull(row.used_at),
    notes: row.notes || null,
  };
  if (includePrice) {
    dto.unitPriceCharged = String(row.unit_price_charged);
  }
  return dto;
}

async function fetchOrderPartUsageRows(conn, serviceOrderId) {
  const [rows] = await conn.query(
    `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
            pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
            pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
            sp.part_number, sp.name AS part_name, sp.quantity_in_stock
       FROM part_usage pu
       JOIN spare_parts sp ON sp.part_id = pu.part_id
      WHERE pu.service_order_id = ?
      ORDER BY pu.part_usage_id ASC`,
    [serviceOrderId]
  );
  return rows;
}

/**
 * GET /api/v1/parts
 * Returns active spare parts. Omits unitPrice for TECHNICIAN; includes it for SERVICE_ADVISOR.
 */
async function getActiveParts(user) {
  const includePrice = user.role === 'SERVICE_ADVISOR';
  const [rows] = await pool.query(
    `SELECT part_id, part_number, name, description, unit_price,
            quantity_in_stock, reorder_level
       FROM spare_parts
      WHERE is_active = 1
      ORDER BY part_id ASC`
  );

  return {
    statusCode: 200,
    data: {
      parts: rows.map((r) => {
        const dto = {
          partId: Number(r.part_id),
          partNumber: r.part_number,
          name: r.name,
          description: r.description || null,
          quantityInStock: Number(r.quantity_in_stock),
          reorderLevel: Number(r.reorder_level),
        };
        if (includePrice) {
          dto.unitPrice = String(r.unit_price);
        }
        return dto;
      }),
    },
  };
}

/**
 * POST /api/v1/advisor/parts/:partId/restock (SERVICE_ADVISOR only)
 * Replenishes spare_parts.quantity_in_stock and logs a PURCHASE movement.
 * Rejects inactive parts (404). Never writes USAGE movements.
 */
async function restockPart(partId, payload, user) {
  const body = payload && typeof payload === 'object' ? payload : {};
  const quantity = Number(body.quantity);
  if (!Number.isInteger(quantity) || quantity <= 0 || quantity > 100000) {
    return { statusCode: 400, error: 'quantity must be a positive integer (1..100000)' };
  }

  let notes = null;
  if (Object.hasOwn(body, 'notes') && body.notes !== null) {
    if (typeof body.notes !== 'string') {
      return { statusCode: 400, error: 'notes must be a string or null' };
    }
    const trimmed = body.notes.trim();
    if (trimmed.length > 500) {
      return { statusCode: 400, error: 'notes exceeds 500 characters' };
    }
    notes = trimmed.length === 0 ? null : trimmed;
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [partRows] = await conn.query(
      `SELECT part_id, part_number, name, unit_price, quantity_in_stock, reorder_level, is_active
         FROM spare_parts
        WHERE part_id = ?
        FOR UPDATE`,
      [partId]
    );
    if (partRows.length === 0 || !partRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active spare part not found' };
    }
    const part = partRows[0];
    const newStock = Number(part.quantity_in_stock) + quantity;

    await conn.query(
      'UPDATE spare_parts SET quantity_in_stock = ? WHERE part_id = ?',
      [newStock, partId]
    );

    const [mvRes] = await conn.query(
      `INSERT INTO stock_movements
        (part_id, movement_type, quantity_change, quantity_after,
         service_order_id, part_usage_id, performed_by, notes)
       VALUES (?, 'PURCHASE', ?, ?, NULL, NULL, ?, ?)`,
      [partId, quantity, newStock, user.userId, notes || 'Stock replenished by advisor']
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_RESTOCKED', 'spare_parts', ?, ?)`,
      [
        user.userId,
        String(partId),
        JSON.stringify({
          partId,
          quantityAdded: quantity,
          quantityAfter: newStock,
          stockMovementId: Number(mvRes.insertId),
        }),
      ]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        part: {
          partId: Number(part.part_id),
          partNumber: part.part_number,
          name: part.name,
          unitPrice: String(part.unit_price),
          quantityInStock: newStock,
          reorderLevel: Number(part.reorder_level),
        },
        stockMovementId: Number(mvRes.insertId),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * GET /api/v1/service-orders/:id/parts
 * TECHNICIAN (actively assigned, 403-before-404) or SERVICE_ADVISOR.
 */
async function getOrderParts(serviceOrderId, user) {
  const conn = await pool.getConnection();
  try {
    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned) {
        return { statusCode: 403, error: 'Access denied' };
      }
    }

    const [orderRows] = await conn.query(
      'SELECT service_order_id, status FROM service_orders WHERE service_order_id = ? LIMIT 1',
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      return user.role === 'TECHNICIAN'
        ? { statusCode: 403, error: 'Access denied' }
        : { statusCode: 404, error: 'Service order not found' };
    }

    const rows = await fetchOrderPartUsageRows(conn, serviceOrderId);
    const includePrice = user.role === 'SERVICE_ADVISOR';
    return {
      statusCode: 200,
      data: {
        serviceOrderId,
        orderStatus: orderRows[0].status,
        parts: rows.map((r) => formatPartUsageDto(r, includePrice)),
      },
    };
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/parts
 * Requests a spare part on an IN_SERVICE order (TECHNICIAN actively assigned or SERVICE_ADVISOR).
 * - If stock >= quantityRequested: status = 'AVAILABLE', order stays IN_SERVICE.
 * - If stock < quantityRequested: status = 'UNAVAILABLE', order transitions IN_SERVICE -> WAITING_FOR_PARTS,
 *   clears estimated_completion = NULL, writes 1 status_history row (changed_by = user.userId).
 * - NEVER deducts stock or writes USAGE movements.
 */
async function requestPartForOrder(serviceOrderId, payload, user) {
  if (!user.employeeId) {
    return { statusCode: 403, error: 'Active employee profile required' };
  }

  const body = payload && typeof payload === 'object' ? payload : {};
  const partId = Number(body.partId);
  const quantityRequested = Number(body.quantityRequested);
  if (!Number.isInteger(partId) || partId <= 0) {
    return { statusCode: 400, error: 'Valid partId is required' };
  }
  if (!Number.isInteger(quantityRequested) || quantityRequested <= 0 || quantityRequested > 10000) {
    return { statusCode: 400, error: 'quantityRequested must be a positive integer' };
  }

  let notes = null;
  if (Object.hasOwn(body, 'notes') && body.notes !== null) {
    if (typeof body.notes !== 'string') {
      return { statusCode: 400, error: 'notes must be a string or null' };
    }
    const trimmed = body.notes.trim();
    if (trimmed.length > 500) {
      return { statusCode: 400, error: 'notes exceeds 500 characters' };
    }
    notes = trimmed.length === 0 ? null : trimmed;
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock service_orders FIRST (with 403-before-404 for TECHNICIAN).
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );

    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned || orderRows.length === 0) {
        await conn.rollback();
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }

    if (orderRows[0].status !== 'IN_SERVICE') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_IN_SERVICE',
        error: `Parts can only be requested while order is IN_SERVICE (current: ${orderRows[0].status})`,
      };
    }

    // 2. Lock target spare_parts row.
    const [partRows] = await conn.query(
      `SELECT part_id, part_number, name, unit_price, quantity_in_stock, is_active
         FROM spare_parts
        WHERE part_id = ?
        FOR UPDATE`,
      [partId]
    );
    if (partRows.length === 0 || !partRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active spare part not found' };
    }
    const part = partRows[0];

    // Check combined active unissued demand on this order + new request against live stock.
    const [existingActive] = await conn.query(
      `SELECT COALESCE(SUM(quantity_requested - quantity_used), 0) AS existing_demand
         FROM part_usage
        WHERE service_order_id = ?
          AND part_id = ?
          AND status IN ('REQUESTED', 'AVAILABLE')
        FOR UPDATE`,
      [serviceOrderId, partId]
    );
    const totalDemand = Number(existingActive[0].existing_demand) + quantityRequested;
    const isAvailable = Number(part.quantity_in_stock) >= totalDemand;
    const partUsageStatus = isAvailable ? 'AVAILABLE' : 'UNAVAILABLE';

    const [insRes] = await conn.query(
      `INSERT INTO part_usage
        (service_order_id, part_id, requested_by, quantity_requested, quantity_used,
         unit_price_charged, status, fulfilled_at, notes)
       VALUES (?, ?, ?, ?, 0, ?, ?, ?, ?)`,
      [
        serviceOrderId,
        partId,
        user.employeeId,
        quantityRequested,
        part.unit_price,
        partUsageStatus,
        isAvailable ? new Date() : null,
        notes,
      ]
    );
    const partUsageId = Number(insRes.insertId);

    let nextOrderStatus = 'IN_SERVICE';
    if (!isAvailable) {
      nextOrderStatus = 'WAITING_FOR_PARTS';
      await conn.query(
        `UPDATE service_orders
            SET status = 'WAITING_FOR_PARTS',
                estimated_completion = NULL
          WHERE service_order_id = ?`,
        [serviceOrderId]
      );
      await conn.query(
        `INSERT INTO status_history
          (service_order_id, old_status, new_status, changed_by, reason)
         VALUES (?, 'IN_SERVICE', 'WAITING_FOR_PARTS', ?, ?)`,
        [serviceOrderId, user.userId, `Part unavailable: ${part.name}`]
      );
    }

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_REQUESTED', 'part_usage', ?, ?)`,
      [
        user.userId,
        String(partUsageId),
        JSON.stringify({
          serviceOrderId,
          partId,
          quantityRequested,
          status: partUsageStatus,
          orderStatusAfter: nextOrderStatus,
        }),
      ]
    );

    const [createdRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
              pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
              pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
              sp.part_number, sp.name AS part_name, sp.quantity_in_stock
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ?
        LIMIT 1`,
      [partUsageId]
    );

    await conn.commit();

    return {
      statusCode: 201,
      data: {
        orderStatus: nextOrderStatus,
        partUsage: formatPartUsageDto(
          createdRows[0],
          user.role === 'SERVICE_ADVISOR'
        ),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * PATCH /api/v1/service-orders/:id/parts/:partUsageId/mark-available (SERVICE_ADVISOR only)
 * Marks an UNAVAILABLE/REQUESTED part_usage row AVAILABLE once live stock covers it.
 * NEVER deducts stock or writes USAGE movements.
 */
async function markPartRequestAvailable(serviceOrderId, partUsageId, user) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [orderRows] = await conn.query(
      'SELECT service_order_id, status FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    if (
      orderRows[0].status !== 'IN_SERVICE' &&
      orderRows[0].status !== 'WAITING_FOR_PARTS'
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_ORDER_STATUS',
        error: `Cannot mark part available on order in status ${orderRows[0].status}`,
      };
    }

    const [puRows] = await conn.query(
      `SELECT part_usage_id, service_order_id, part_id, quantity_requested, quantity_used, status
         FROM part_usage
        WHERE part_usage_id = ? AND service_order_id = ?
        FOR UPDATE`,
      [partUsageId, serviceOrderId]
    );
    if (puRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Part request not found on this order' };
    }
    const pu = puRows[0];
    if (pu.status !== 'UNAVAILABLE' && pu.status !== 'REQUESTED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_PART_STATUS',
        error: `Part request in status ${pu.status} cannot be marked available`,
      };
    }

    const [partRows] = await conn.query(
      'SELECT part_id, quantity_in_stock, is_active FROM spare_parts WHERE part_id = ? FOR UPDATE',
      [pu.part_id]
    );
    if (partRows.length === 0 || !partRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active spare part not found' };
    }

    const remainingNeeded = Number(pu.quantity_requested) - Number(pu.quantity_used);
    if (Number(partRows[0].quantity_in_stock) < remainingNeeded) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INSUFFICIENT_STOCK',
        error: `Insufficient stock (in stock: ${partRows[0].quantity_in_stock}, needed: ${remainingNeeded})`,
      };
    }

    await conn.query(
      `UPDATE part_usage
          SET status = 'AVAILABLE',
              fulfilled_at = COALESCE(fulfilled_at, CURRENT_TIMESTAMP)
        WHERE part_usage_id = ? AND service_order_id = ?`,
      [partUsageId, serviceOrderId]
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_MARKED_AVAILABLE', 'part_usage', ?, ?)`,
      [user.userId, String(partUsageId), JSON.stringify({ serviceOrderId, partUsageId })]
    );

    const [updatedRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
              pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
              pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
              sp.part_number, sp.name AS part_name, sp.quantity_in_stock
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ?
        LIMIT 1`,
      [partUsageId]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        partUsage: formatPartUsageDto(updatedRows[0], true),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * PATCH /api/v1/service-orders/:id/parts/:partUsageId/mark-unavailable
 * Explicit pause-again action (Safeguard 6) when stock runs out before issue:
 * marks an unissued request (quantity_used === 0) UNAVAILABLE and atomically pauses
 * the order IN_SERVICE -> WAITING_FOR_PARTS (clearing estimated_completion = NULL,
 * writing 1 status_history row, zero stock/movement changes).
 */
async function markPartRequestUnavailableAndPause(serviceOrderId, partUsageId, user) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [orderRows] = await conn.query(
      'SELECT service_order_id, status FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [serviceOrderId]
    );

    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned || orderRows.length === 0) {
        await conn.rollback();
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }

    if (orderRows[0].status !== 'IN_SERVICE') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_IN_SERVICE',
        error: `Order must be IN_SERVICE to pause for unavailable parts (current: ${orderRows[0].status})`,
      };
    }

    const [puRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.part_id, pu.quantity_requested, pu.quantity_used, pu.status,
              sp.name AS part_name
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ? AND pu.service_order_id = ?
        FOR UPDATE`,
      [partUsageId, serviceOrderId]
    );
    if (puRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Part request not found on this order' };
    }
    const pu = puRows[0];
    if (
      Number(pu.quantity_used) !== 0 ||
      (pu.status !== 'AVAILABLE' && pu.status !== 'REQUESTED')
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'PART_NOT_PAUSABLE',
        error: 'Only unissued REQUESTED/AVAILABLE part requests can be marked unavailable',
      };
    }

    await conn.query(
      `UPDATE part_usage
          SET status = 'UNAVAILABLE',
              fulfilled_at = NULL
        WHERE part_usage_id = ? AND service_order_id = ?`,
      [partUsageId, serviceOrderId]
    );

    await conn.query(
      `UPDATE service_orders
          SET status = 'WAITING_FOR_PARTS',
              estimated_completion = NULL
        WHERE service_order_id = ?`,
      [serviceOrderId]
    );

    await conn.query(
      `INSERT INTO status_history
        (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, 'IN_SERVICE', 'WAITING_FOR_PARTS', ?, ?)`,
      [serviceOrderId, user.userId, `Part out of stock before issue: ${pu.part_name}`]
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_MARKED_UNAVAILABLE', 'part_usage', ?, ?)`,
      [user.userId, String(partUsageId), JSON.stringify({ serviceOrderId, partUsageId })]
    );

    const [updatedRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
              pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
              pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
              sp.part_number, sp.name AS part_name, sp.quantity_in_stock
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ?
        LIMIT 1`,
      [partUsageId]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        orderStatus: 'WAITING_FOR_PARTS',
        partUsage: formatPartUsageDto(
          updatedRows[0],
          user.role === 'SERVICE_ADVISOR'
        ),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * PATCH /api/v1/service-orders/:id/parts/:partUsageId/cancel
 * Pre-issue cancellation ONLY (quantity_used === 0).
 */
async function cancelPartRequest(serviceOrderId, partUsageId, user) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [orderRows] = await conn.query(
      'SELECT service_order_id, status FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [serviceOrderId]
    );

    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned || orderRows.length === 0) {
        await conn.rollback();
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }

    if (
      orderRows[0].status !== 'IN_SERVICE' &&
      orderRows[0].status !== 'WAITING_FOR_PARTS'
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_ORDER_STATUS',
        error: `Part requests cannot be cancelled on order in status ${orderRows[0].status}`,
      };
    }

    const [puRows] = await conn.query(
      `SELECT part_usage_id, quantity_used, status
         FROM part_usage
        WHERE part_usage_id = ? AND service_order_id = ?
        FOR UPDATE`,
      [partUsageId, serviceOrderId]
    );
    if (puRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Part request not found on this order' };
    }
    const pu = puRows[0];
    if (
      Number(pu.quantity_used) > 0 ||
      pu.status === 'USED' ||
      pu.status === 'CANCELLED'
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CANNOT_CANCEL_ISSUED_PART',
        error: 'Cannot cancel a part request that has already been issued or cancelled',
      };
    }

    await conn.query(
      `UPDATE part_usage
          SET status = 'CANCELLED'
        WHERE part_usage_id = ? AND service_order_id = ?`,
      [partUsageId, serviceOrderId]
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_REQUEST_CANCELLED', 'part_usage', ?, ?)`,
      [user.userId, String(partUsageId), JSON.stringify({ serviceOrderId, partUsageId })]
    );

    const [updatedRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
              pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
              pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
              sp.part_number, sp.name AS part_name, sp.quantity_in_stock
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ?
        LIMIT 1`,
      [partUsageId]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        partUsage: formatPartUsageDto(
          updatedRows[0],
          user.role === 'SERVICE_ADVISOR'
        ),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/parts/:partUsageId/issue
 * Full issue ONLY (single app-owned transaction, does NOT call sp_use_part).
 * Computes `newUsedQty` once from the locked row, deducts stock once, writes 1 USAGE row.
 */
async function issuePartRequest(serviceOrderId, partUsageId, payload, user) {
  const body = payload && typeof payload === 'object' ? payload : {};
  const hasQtyInput =
    Object.hasOwn(body, 'quantityToUse') &&
    body.quantityToUse !== undefined &&
    body.quantityToUse !== null;

  let suppliedQty = null;
  if (hasQtyInput) {
    suppliedQty = Number(body.quantityToUse);
    if (!Number.isInteger(suppliedQty) || suppliedQty <= 0) {
      return {
        statusCode: 400,
        code: 'PARTIAL_ISSUE_NOT_SUPPORTED',
        error: 'quantityToUse must be a positive integer equal to quantityRequested',
      };
    }
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock service_orders FIRST (403-before-404 for TECHNICIAN).
    const [orderRows] = await conn.query(
      'SELECT service_order_id, status FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [serviceOrderId]
    );
    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned || orderRows.length === 0) {
        await conn.rollback();
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }

    if (orderRows[0].status !== 'IN_SERVICE') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_IN_SERVICE',
        error: `Parts can only be issued while order is IN_SERVICE (current: ${orderRows[0].status})`,
      };
    }

    // 2. Lock part_usage row (cross-order check).
    const [puRows] = await conn.query(
      `SELECT part_usage_id, part_id, quantity_requested, quantity_used, status
         FROM part_usage
        WHERE part_usage_id = ? AND service_order_id = ?
        FOR UPDATE`,
      [partUsageId, serviceOrderId]
    );
    if (puRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Part request not found on this order' };
    }
    const pu = puRows[0];
    const requestedQty = Number(pu.quantity_requested);
    const currentUsedQty = Number(pu.quantity_used);

    if (
      (pu.status !== 'AVAILABLE' && pu.status !== 'REQUESTED') ||
      currentUsedQty !== 0
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'PART_NOT_ISSUABLE',
        error: `Part request in status ${pu.status} (used: ${currentUsedQty}) cannot be issued`,
      };
    }

    // Full issue only (Safeguard 2).
    const issueQty = hasQtyInput ? suppliedQty : requestedQty;
    if (issueQty !== requestedQty) {
      await conn.rollback();
      return {
        statusCode: 400,
        code: 'PARTIAL_ISSUE_NOT_SUPPORTED',
        error: `Full issue only: quantityToUse (${issueQty}) must equal quantityRequested (${requestedQty})`,
      };
    }

    // 3. Lock spare_parts row and recheck live stock.
    const [partRows] = await conn.query(
      'SELECT part_id, quantity_in_stock, is_active FROM spare_parts WHERE part_id = ? FOR UPDATE',
      [pu.part_id]
    );
    if (partRows.length === 0 || !partRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active spare part not found' };
    }
    const liveStock = Number(partRows[0].quantity_in_stock);
    if (liveStock < issueQty) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INSUFFICIENT_STOCK',
        error: `Insufficient stock to issue (in stock: ${liveStock}, needed: ${issueQty}). Mark unavailable to pause order.`,
      };
    }

    // Single lock-time computation for newUsedQty, nextStatus, and newStock.
    const newUsedQty = currentUsedQty + issueQty;
    const nextStatus = newUsedQty === requestedQty ? 'USED' : 'AVAILABLE';
    const newStock = liveStock - issueQty;

    await conn.query(
      'UPDATE spare_parts SET quantity_in_stock = ? WHERE part_id = ?',
      [newStock, pu.part_id]
    );

    await conn.query(
      `UPDATE part_usage
          SET quantity_used = ?,
              status = ?,
              fulfilled_at = COALESCE(fulfilled_at, CURRENT_TIMESTAMP),
              used_at = CURRENT_TIMESTAMP
        WHERE part_usage_id = ? AND service_order_id = ?`,
      [newUsedQty, nextStatus, partUsageId, serviceOrderId]
    );

    const [mvRes] = await conn.query(
      `INSERT INTO stock_movements
        (part_id, movement_type, quantity_change, quantity_after,
         service_order_id, part_usage_id, performed_by, notes)
       VALUES (?, 'USAGE', ?, ?, ?, ?, ?, 'Part issued to service order')`,
      [pu.part_id, -issueQty, newStock, serviceOrderId, partUsageId, user.userId]
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PART_ISSUED', 'part_usage', ?, ?)`,
      [
        user.userId,
        String(partUsageId),
        JSON.stringify({
          serviceOrderId,
          partUsageId,
          partId: Number(pu.part_id),
          issueQty,
          newUsedQty,
          status: nextStatus,
          stockAfter: newStock,
          stockMovementId: Number(mvRes.insertId),
        }),
      ]
    );

    const [updatedRows] = await conn.query(
      `SELECT pu.part_usage_id, pu.service_order_id, pu.part_id,
              pu.quantity_requested, pu.quantity_used, pu.unit_price_charged,
              pu.status, pu.requested_at, pu.fulfilled_at, pu.used_at, pu.notes,
              sp.part_number, sp.name AS part_name, sp.quantity_in_stock
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.part_usage_id = ?
        LIMIT 1`,
      [partUsageId]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        partUsage: formatPartUsageDto(
          updatedRows[0],
          user.role === 'SERVICE_ADVISOR'
        ),
        stockMovementId: Number(mvRes.insertId),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/resume
 * Resumes WAITING_FOR_PARTS -> IN_SERVICE (TECHNICIAN actively assigned or SERVICE_ADVISOR).
 * Safeguard 6: Locks service_orders, part_usage (ORDER BY part_usage_id ASC FOR UPDATE),
 * and referenced spare_parts (ORDER BY part_id ASC FOR UPDATE), rejects any REQUESTED/UNAVAILABLE
 * rows AND rejects if combined remaining demand per part_id across active requests exceeds live stock.
 * Leaves estimated_completion = NULL and NEVER deducts stock or writes USAGE.
 */
async function resumeServiceOrder(serviceOrderId, user) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock service_orders FIRST (403-before-404 for TECHNICIAN).
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status, received_at, estimated_completion, reported_problem
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    if (user.role === 'TECHNICIAN') {
      const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
      if (!assigned || orderRows.length === 0) {
        await conn.rollback();
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }

    if (orderRows[0].status !== 'WAITING_FOR_PARTS') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_STATUS_TRANSITION',
        error: `Only WAITING_FOR_PARTS orders can be resumed (current: ${orderRows[0].status})`,
      };
    }

    // 2. Lock all part_usage rows for this order deterministically.
    const [puRows] = await conn.query(
      `SELECT part_usage_id, part_id, quantity_requested, quantity_used, status
         FROM part_usage
        WHERE service_order_id = ?
        ORDER BY part_usage_id ASC
        FOR UPDATE`,
      [serviceOrderId]
    );

    const hasBlocking = puRows.some(
      (r) => r.status === 'REQUESTED' || r.status === 'UNAVAILABLE'
    );
    if (hasBlocking) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'PARTS_STILL_UNAVAILABLE',
        error: 'All requested parts must be marked available or cancelled before resuming',
      };
    }

    // 3. Aggregate combined remaining demand per part_id across active unissued (AVAILABLE) requests.
    const demandByPartId = new Map();
    for (const r of puRows) {
      if (r.status === 'AVAILABLE') {
        const rem = Number(r.quantity_requested) - Number(r.quantity_used);
        if (rem > 0) {
          const pid = Number(r.part_id);
          demandByPartId.set(pid, (demandByPartId.get(pid) || 0) + rem);
        }
      }
    }

    if (demandByPartId.size > 0) {
      const partIds = [...demandByPartId.keys()].sort((a, b) => a - b);
      const [partRows] = await conn.query(
        `SELECT part_id, name, quantity_in_stock, is_active
           FROM spare_parts
          WHERE part_id IN (?)
          ORDER BY part_id ASC
          FOR UPDATE`,
        [partIds]
      );
      const partById = new Map(partRows.map((p) => [Number(p.part_id), p]));
      for (const pid of partIds) {
        const p = partById.get(pid);
        const needed = demandByPartId.get(pid);
        if (!p || !p.is_active || Number(p.quantity_in_stock) < needed) {
          await conn.rollback();
          return {
            statusCode: 409,
            code: 'INSUFFICIENT_STOCK',
            error: `Insufficient live stock for ${p ? p.name : `part ${pid}`} (in stock: ${p ? p.quantity_in_stock : 0}, combined order demand: ${needed})`,
          };
        }
      }
    }

    // 4. Transition WAITING_FOR_PARTS -> IN_SERVICE (leave estimated_completion unchanged / NULL).
    await conn.query(
      `UPDATE service_orders
          SET status = 'IN_SERVICE'
        WHERE service_order_id = ?`,
      [serviceOrderId]
    );
    await conn.query(
      `INSERT INTO status_history
        (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, 'WAITING_FOR_PARTS', 'IN_SERVICE', ?, 'Required parts are available')`,
      [serviceOrderId, user.userId]
    );
    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ORDER_RESUMED', 'service_orders', ?, ?)`,
      [user.userId, String(serviceOrderId), JSON.stringify({ serviceOrderId, status: 'IN_SERVICE' })]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        serviceOrderId,
        orderNumber: formatOrderNumber(serviceOrderId, orderRows[0].received_at),
        status: 'IN_SERVICE',
        estimatedCompletion: toIsoOrNull(orderRows[0].estimated_completion),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/complete (TECHNICIAN ONLY — SRS Table 3)
 * - Lock-first + 403-before-404 active assignment check.
 * - Safeguard 1: Requires >= 1 non-CANCELLED service_order_items row AND all non-CANCELLED items DONE.
 * - Parts gate: Requires 0 part_usage rows in ('REQUESTED','AVAILABLE','UNAVAILABLE').
 * - Safeguard 7: Exact BigInt 10^-4 summation across non-CANCELLED service_order_items + USED part_usage
 *   with single final round-half-up to DECIMAL(12,2). Never copies estimated_cost.
 */
async function completeServiceOrder(serviceOrderId, user) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock service_orders FIRST + 403-before-404 active technician check.
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status, received_at, estimated_completion
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
    if (!assigned || orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 403, error: 'Access denied' };
    }

    if (orderRows[0].status !== 'IN_SERVICE') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_STATUS_TRANSITION',
        error: `Only IN_SERVICE orders can be completed (current: ${orderRows[0].status})`,
      };
    }

    // 2. Lock service_order_items (ORDER BY item_id ASC FOR UPDATE) and enforce non-empty DONE checklist.
    const [itemRows] = await conn.query(
      `SELECT item_id, quantity, price_charged, work_status
         FROM service_order_items
        WHERE service_order_id = ?
        ORDER BY item_id ASC
        FOR UPDATE`,
      [serviceOrderId]
    );
    const activeItems = itemRows.filter((r) => r.work_status !== 'CANCELLED');
    if (
      activeItems.length === 0 ||
      activeItems.some((r) => r.work_status !== 'DONE')
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CHECKLIST_INCOMPLETE',
        error:
          'At least one non-cancelled service item is required and all active checklist items must be DONE before completing the order',
      };
    }

    // 3. Lock part_usage (ORDER BY part_usage_id ASC FOR UPDATE) and enforce zero unresolved requests.
    const [puRows] = await conn.query(
      `SELECT part_usage_id, quantity_used, unit_price_charged, status
         FROM part_usage
        WHERE service_order_id = ?
        ORDER BY part_usage_id ASC
        FOR UPDATE`,
      [serviceOrderId]
    );
    const hasUnresolvedParts = puRows.some(
      (r) =>
        r.status === 'REQUESTED' ||
        r.status === 'AVAILABLE' ||
        r.status === 'UNAVAILABLE'
    );
    if (hasUnresolvedParts) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'UNRESOLVED_PART_REQUESTS',
        error: 'All part requests must be issued (USED) or cancelled before completing the order',
      };
    }

    // 4. Safeguard 7: Exact BigInt 10^-4 summation with single final round-half-up to DECIMAL(12,2).
    let totalTenThousandths = 0n;
    for (const item of activeItems) {
      const q = parseQuantityStringToHundredths(String(item.quantity));
      const p = parseMoneyStringToCents(String(item.price_charged));
      if (!q.ok || !p.ok) {
        await conn.rollback();
        return { statusCode: 500, error: 'Invalid numeric data on service item' };
      }
      totalTenThousandths += q.hundredths * p.cents;
    }
    for (const pu of puRows) {
      if (pu.status !== 'USED') continue;
      const p = parseMoneyStringToCents(String(pu.unit_price_charged));
      if (!p.ok) {
        await conn.rollback();
        return { statusCode: 500, error: 'Invalid numeric data on part usage' };
      }
      const qHundredths = BigInt(Number(pu.quantity_used)) * 100n;
      totalTenThousandths += qHundredths * p.cents;
    }

    // Single final round-half-up from 10^-4 to 10^-2 (cents).
    const finalCostCents = (totalTenThousandths + 50n) / 100n;
    if (finalCostCents > MAX_MONEY_CENTS) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'FINAL_COST_OVERFLOW',
        error: 'Computed final_cost exceeds DECIMAL(12,2) limit',
      };
    }
    const finalCostDecimal = formatScaled2(finalCostCents);

    // 5. Persist status = COMPLETED, completed_at, final_cost + 1 status_history row + audit_logs.
    await conn.query(
      `UPDATE service_orders
          SET status = 'COMPLETED',
              completed_at = CURRENT_TIMESTAMP,
              final_cost = ?
        WHERE service_order_id = ?`,
      [finalCostDecimal, serviceOrderId]
    );
    await conn.query(
      `INSERT INTO status_history
        (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, 'IN_SERVICE', 'COMPLETED', ?, NULL)`,
      [serviceOrderId, user.userId]
    );
    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ORDER_COMPLETED', 'service_orders', ?, ?)`,
      [
        user.userId,
        String(serviceOrderId),
        JSON.stringify({
          serviceOrderId,
          status: 'COMPLETED',
          finalCostCents: Number(finalCostCents),
        }),
      ]
    );

    await conn.commit();

    // Technician-safe response: zero financial totals or unit prices exposed.
    return {
      statusCode: 200,
      data: {
        serviceOrderId,
        orderNumber: formatOrderNumber(serviceOrderId, orderRows[0].received_at),
        status: 'COMPLETED',
        estimatedCompletion: toIsoOrNull(orderRows[0].estimated_completion),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

module.exports = {
  getActiveParts,
  restockPart,
  getOrderParts,
  requestPartForOrder,
  markPartRequestAvailable,
  markPartRequestUnavailableAndPause,
  cancelPartRequest,
  issuePartRequest,
  resumeServiceOrder,
  completeServiceOrder,
};
