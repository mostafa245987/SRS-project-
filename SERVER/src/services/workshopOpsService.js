const pool = require('../db/pool');
const { hashPassword } = require('./authService');
const { parseMoneyStringToCents, formatScaled2 } = require('../utils/money');

/**
 * Checkpoint 2 Service — Workshop Operations (SRS FR-11, FR-12, FR-16, FR-17, FR-18).
 *
 * SRS Rulings:
 * - FR-11 Cancellations: Supports `PENDING -> CANCELLED` (reason required),
 *   `IN_SERVICE -> CANCELLED` (customer approval + reason required), and
 *   `WAITING_FOR_PARTS -> CANCELLED` (customer refusal + reason required).
 *   Terminal `DELIVERED` / `CANCELLED` and `COMPLETED` orders cannot be cancelled.
 *   Unissued `part_usage` rows (`quantity_used = 0`) are cancelled; already-`USED`
 *   rows and `spare_parts.quantity_in_stock` are preserved untouched (no silent
 *   stock corruption). Existing invoices & payments are never mutated/deleted (NFR-02/05).
 * - FR-11 Rework (`COMPLETED -> IN_SERVICE`): Explicitly marked as "(rework, proposal)"
 *   in SRS Table 3, so it is NOT implemented.
 * - FR-13 Discounts: Fixed at `0.00` (SRS lists discount as an invoice field without
 *   specifying an advisor discount authorization workflow).
 */

const VALID_ROLES = new Set(['ADMIN', 'SERVICE_ADVISOR', 'TECHNICIAN']);

function toIsoOrNull(val) {
  if (!val) return null;
  const d = val instanceof Date ? val : new Date(val);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function parsePositiveIntId(raw) {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : null;
}

function formatOrderNumber(serviceOrderId, receivedAt) {
  const year = receivedAt
    ? new Date(receivedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `SO-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-12: Deduplicated In-App Notifications
// ─────────────────────────────────────────────────────────────────────────────

async function createNotificationOnce(
  conn,
  { customerId, serviceOrderId = null, notificationType, message, dedupKey }
) {
  const [existing] = await conn.query(
    'SELECT notification_id FROM notification_dedup_keys WHERE dedup_key = ? LIMIT 1',
    [dedupKey]
  );
  if (existing.length > 0) {
    return { created: false, notificationId: Number(existing[0].notification_id) };
  }

  const [ins] = await conn.query(
    `INSERT INTO notifications
       (customer_id, service_order_id, notification_type, message, channel, is_read)
     VALUES (?, ?, ?, ?, 'IN_APP', 0)`,
    [customerId, serviceOrderId, notificationType, message]
  );
  const notificationId = Number(ins.insertId);

  const [dedupRes] = await conn.query(
    'INSERT IGNORE INTO notification_dedup_keys (dedup_key, notification_id) VALUES (?, ?)',
    [dedupKey, notificationId]
  );

  if (dedupRes.affectedRows === 0) {
    // Lost race on dedup_key; clean up duplicate notification row
    await conn.query('DELETE FROM notifications WHERE notification_id = ?', [
      notificationId,
    ]);
    const [[winner]] = await conn.query(
      'SELECT notification_id FROM notification_dedup_keys WHERE dedup_key = ?',
      [dedupKey]
    );
    return {
      created: false,
      notificationId: winner ? Number(winner.notification_id) : null,
    };
  }

  return { created: true, notificationId };
}

async function listCustomerNotifications({ actorUser }) {
  const [custs] = await pool.query(
    'SELECT customer_id FROM customers WHERE user_id = ? AND is_active = 1 LIMIT 1',
    [actorUser.userId]
  );
  if (custs.length === 0) {
    return { statusCode: 403, error: 'Active customer profile not found' };
  }
  const customerId = Number(custs[0].customer_id);

  const [rows] = await pool.query(
    `SELECT notification_id, service_order_id, notification_type, message,
            is_read, created_at, read_at
       FROM notifications
      WHERE customer_id = ? AND channel = 'IN_APP'
      ORDER BY created_at DESC, notification_id DESC
      LIMIT 100`,
    [customerId]
  );

  return {
    statusCode: 200,
    data: {
      notifications: rows.map((r) => ({
        notificationId: Number(r.notification_id),
        serviceOrderId: r.service_order_id ? Number(r.service_order_id) : null,
        notificationType: r.notification_type,
        message: r.message,
        isRead: Boolean(r.is_read),
        createdAt: toIsoOrNull(r.created_at),
        readAt: toIsoOrNull(r.read_at),
      })),
    },
  };
}

async function markNotificationRead({ notificationId: rawId, actorUser }) {
  const notificationId = parsePositiveIntId(rawId);
  if (!notificationId) {
    return { statusCode: 400, error: 'Invalid notificationId' };
  }

  const [rows] = await pool.query(
    `SELECT n.notification_id, c.user_id AS customer_user_id
       FROM notifications n
       JOIN customers c ON c.customer_id = n.customer_id
      WHERE n.notification_id = ?
      LIMIT 1`,
    [notificationId]
  );

  // 403-before-404 owner check
  if (
    rows.length === 0 ||
    Number(rows[0].customer_user_id) !== Number(actorUser.userId)
  ) {
    return {
      statusCode: 403,
      error: 'Forbidden: you do not have access to this notification',
    };
  }

  await pool.query(
    'UPDATE notifications SET is_read = 1, read_at = COALESCE(read_at, CURRENT_TIMESTAMP) WHERE notification_id = ?',
    [notificationId]
  );

  return {
    statusCode: 200,
    data: { notificationId, isRead: true },
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-11: Advisor Cancellations (PENDING / IN_SERVICE / WAITING_FOR_PARTS -> CANCELLED)
// ─────────────────────────────────────────────────────────────────────────────

async function cancelServiceOrder({ serviceOrderId: rawId, actorUser, body }) {
  const orderId = parsePositiveIntId(rawId);
  if (!orderId) {
    return { statusCode: 400, error: 'Invalid service order id' };
  }

  const reason =
    body && typeof body.reason === 'string' ? body.reason.trim() : '';
  if (!reason || reason.length > 1000) {
    return {
      statusCode: 400,
      code: 'CANCELLATION_REASON_REQUIRED',
      error: 'A non-empty cancellation reason (1..1000 characters) is required',
    };
  }

  const customerApprovedCancellation =
    body && body.customerApprovedCancellation === true;
  const customerRefusedDelay = body && body.customerRefusedDelay === true;

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Lock service_orders FIRST
    const [orderRows] = await conn.query(
      `SELECT service_order_id, customer_id, status, received_at,
              cancellation_reason
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const order = orderRows[0];

    if (
      order.status === 'DELIVERED' ||
      order.status === 'CANCELLED' ||
      order.status === 'COMPLETED'
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_CANCELLATION_STATUS',
        error: `Cannot cancel service order with status ${order.status}`,
      };
    }

    // SRS Table 3 preconditions
    if (order.status === 'IN_SERVICE' && !customerApprovedCancellation) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_APPROVAL_REQUIRED',
        error:
          'Customer approval is required to cancel an IN_SERVICE order (SRS Table 3)',
      };
    }
    if (order.status === 'WAITING_FOR_PARTS' && !customerRefusedDelay) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_REFUSAL_REQUIRED',
        error:
          'Customer refusal of delay is required to cancel a WAITING_FOR_PARTS order (SRS Table 3)',
      };
    }

    // Lock part_usage rows in deterministic order: cancel ONLY unissued requests (quantity_used = 0).
    // Already-USED rows and spare_parts.quantity_in_stock remain completely untouched.
    const [partRows] = await conn.query(
      `SELECT part_usage_id, status, quantity_used
         FROM part_usage
        WHERE service_order_id = ?
        ORDER BY part_usage_id ASC
        FOR UPDATE`,
      [orderId]
    );

    let cancelledPartRequests = 0;
    let preservedUsedParts = 0;
    for (const p of partRows) {
      if (p.status === 'USED' || Number(p.quantity_used) > 0) {
        preservedUsedParts++;
      } else if (
        p.status === 'REQUESTED' ||
        p.status === 'AVAILABLE' ||
        p.status === 'UNAVAILABLE'
      ) {
        await conn.query(
          "UPDATE part_usage SET status = 'CANCELLED' WHERE part_usage_id = ?",
          [p.part_usage_id]
        );
        cancelledPartRequests++;
      }
    }

    await conn.query(
      `UPDATE service_orders
          SET status = 'CANCELLED',
              cancellation_reason = ?,
              estimated_completion = NULL
        WHERE service_order_id = ?`,
      [reason, orderId]
    );

    await conn.query(
      `INSERT INTO status_history
         (service_order_id, old_status, new_status, changed_by, changed_at, reason)
       VALUES (?, ?, 'CANCELLED', ?, CURRENT_TIMESTAMP, ?)`,
      [orderId, order.status, actorUser.userId, reason]
    );

    const orderNum = formatOrderNumber(orderId, order.received_at);
    await createNotificationOnce(conn, {
      customerId: order.customer_id,
      serviceOrderId: orderId,
      notificationType: 'STATUS_CHANGED',
      message: `Service order ${orderNum} has been cancelled.`,
      dedupKey: `status:${orderId}:CANCELLED`,
    });

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ORDER_CANCELLED', 'service_orders', ?, ?)`,
      [
        actorUser.userId,
        String(orderId),
        JSON.stringify({
          previousStatus: order.status,
          reason,
          customerApprovedCancellation,
          customerRefusedDelay,
          cancelledPartRequests,
          preservedUsedParts,
        }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 200,
      data: {
        serviceOrderId: orderId,
        orderNumber: orderNum,
        status: 'CANCELLED',
        cancellationReason: reason,
        cancelledPartRequests,
        preservedUsedParts,
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-16 / FR-17: Admin Workspace (Overview, Overdue Jobs, Employees, Services, Parts)
// ─────────────────────────────────────────────────────────────────────────────

async function getAdminOverview() {
  const [statusRows] = await pool.query(
    `SELECT status, COUNT(*) AS cnt
       FROM service_orders
      WHERE is_archived = 0
      GROUP BY status`
  );
  const statusCounts = {
    PENDING: 0,
    IN_SERVICE: 0,
    WAITING_FOR_PARTS: 0,
    COMPLETED: 0,
    DELIVERED: 0,
    CANCELLED: 0,
  };
  for (const r of statusRows) {
    statusCounts[r.status] = Number(r.cnt);
  }

  // FR-16: Active orders past estimated_completion (UTC comparison)
  const [overdueRows] = await pool.query(
    `SELECT so.service_order_id, so.status, so.received_at, so.estimated_completion,
            c.full_name AS customer_name, v.plate_number, v.make, v.model, v.model_year
       FROM service_orders so
       JOIN customers c ON c.customer_id = so.customer_id
       JOIN vehicles v ON v.vehicle_id = so.vehicle_id
      WHERE so.is_archived = 0
        AND so.status IN ('PENDING', 'IN_SERVICE', 'WAITING_FOR_PARTS')
        AND so.estimated_completion IS NOT NULL
        AND so.estimated_completion < UTC_TIMESTAMP()
      ORDER BY so.estimated_completion ASC`
  );

  // FR-17: Low-stock spare parts
  const [lowStockRows] = await pool.query(
    `SELECT part_id, part_number, name, unit_price, quantity_in_stock, reorder_level
       FROM spare_parts
      WHERE is_active = 1
        AND quantity_in_stock <= reorder_level
      ORDER BY quantity_in_stock ASC, part_id ASC`
  );

  return {
    statusCode: 200,
    data: {
      statusCounts,
      overdueOrders: overdueRows.map((o) => ({
        serviceOrderId: Number(o.service_order_id),
        orderNumber: formatOrderNumber(o.service_order_id, o.received_at),
        status: o.status,
        estimatedCompletion: toIsoOrNull(o.estimated_completion),
        customerName: o.customer_name,
        plateNumber: o.plate_number,
        vehicleName: `${o.model_year} ${o.make} ${o.model}`,
      })),
      lowStockParts: lowStockRows.map((p) => ({
        partId: Number(p.part_id),
        partNumber: p.part_number,
        name: p.name,
        unitPrice: String(p.unit_price),
        quantityInStock: Number(p.quantity_in_stock),
        reorderLevel: Number(p.reorder_level),
      })),
    },
  };
}

async function listEmployees() {
  const [rows] = await pool.query(
    `SELECT e.employee_id, e.user_id, u.username, e.full_name, e.employee_role,
            e.specialty, e.phone, e.email, e.is_active
       FROM employees e
       JOIN users u ON u.user_id = e.user_id
      ORDER BY e.employee_id ASC`
  );
  return {
    statusCode: 200,
    data: {
      employees: rows.map((r) => ({
        employeeId: Number(r.employee_id),
        userId: Number(r.user_id),
        username: r.username,
        fullName: r.full_name,
        role: r.employee_role,
        specialty: r.specialty || null,
        phone: r.phone || null,
        email: r.email,
        isActive: Boolean(r.is_active),
      })),
    },
  };
}

async function createEmployee({ actorUser, body }) {
  const username =
    body && typeof body.username === 'string' ? body.username.trim() : '';
  const password =
    body && typeof body.password === 'string' ? body.password : '';
  const fullName =
    body && typeof body.fullName === 'string' ? body.fullName.trim() : '';
  const role =
    body && typeof body.role === 'string' ? body.role.trim().toUpperCase() : '';
  const email =
    body && typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
  const phone =
    body && typeof body.phone === 'string' && body.phone.trim()
      ? body.phone.trim()
      : null;
  const specialty =
    body && typeof body.specialty === 'string' && body.specialty.trim()
      ? body.specialty.trim()
      : null;

  if (!username || username.length < 3 || username.length > 50 || /\s/.test(username)) {
    return { statusCode: 400, error: 'username must be 3..50 non-whitespace chars' };
  }
  if (password.length < 8 || password.length > 128) {
    return { statusCode: 400, error: 'password must be 8..128 chars' };
  }
  if (!fullName || fullName.length > 100) {
    return { statusCode: 400, error: 'fullName is required (1..100 chars)' };
  }
  if (!VALID_ROLES.has(role)) {
    return { statusCode: 400, error: 'role must be ADMIN, SERVICE_ADVISOR, or TECHNICIAN' };
  }
  if (!email || email.length > 150) {
    return { statusCode: 400, error: 'email is required (1..150 chars)' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const pwHash = hashPassword(password);
    const [uRes] = await conn.query(
      `INSERT INTO users (username, email, password_hash, role, is_active)
       VALUES (?, ?, ?, ?, 1)`,
      [username, email, pwHash, role]
    );
    const userId = Number(uRes.insertId);
    const [eRes] = await conn.query(
      `INSERT INTO employees (user_id, full_name, employee_role, specialty, phone, email, is_active)
       VALUES (?, ?, ?, ?, ?, ?, 1)`,
      [userId, fullName, role, specialty, phone, email]
    );
    const employeeId = Number(eRes.insertId);

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'EMPLOYEE_CREATED', 'employees', ?, ?)`,
      [actorUser.userId, String(employeeId), JSON.stringify({ username, fullName, role })]
    );
    await conn.commit();

    return {
      statusCode: 201,
      data: {
        employee: {
          employeeId,
          userId,
          username,
          fullName,
          role,
          specialty,
          phone,
          email,
          isActive: true,
        },
      },
    };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      return { statusCode: 409, error: 'Username or email already exists' };
    }
    throw err;
  } finally {
    conn.release();
  }
}

async function updateEmployee({ employeeId: rawId, actorUser, body }) {
  const employeeId = parsePositiveIntId(rawId);
  if (!employeeId) return { statusCode: 400, error: 'Invalid employeeId' };

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query(
      'SELECT employee_id, user_id, full_name, employee_role, is_active FROM employees WHERE employee_id = ? FOR UPDATE',
      [employeeId]
    );
    if (rows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Employee not found' };
    }
    const existing = rows[0];
    const role =
      body && Object.hasOwn(body, 'role')
        ? String(body.role || '').trim().toUpperCase()
        : existing.employee_role;
    if (!VALID_ROLES.has(role)) {
      await conn.rollback();
      return { statusCode: 400, error: 'Invalid employee role' };
    }
    const isActive =
      body && Object.hasOwn(body, 'isActive')
        ? Boolean(body.isActive)
        : Boolean(existing.is_active);
    const fullName =
      body && Object.hasOwn(body, 'fullName')
        ? String(body.fullName || '').trim()
        : existing.full_name;
    if (!fullName || fullName.length > 100) {
      await conn.rollback();
      return { statusCode: 400, error: 'fullName must be 1..100 chars' };
    }

    await conn.query(
      'UPDATE employees SET full_name = ?, employee_role = ?, is_active = ? WHERE employee_id = ?',
      [fullName, role, isActive ? 1 : 0, employeeId]
    );
    await conn.query(
      'UPDATE users SET role = ?, is_active = ? WHERE user_id = ?',
      [role, isActive ? 1 : 0, existing.user_id]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'EMPLOYEE_UPDATED', 'employees', ?, ?)`,
      [actorUser.userId, String(employeeId), JSON.stringify({ fullName, role, isActive })]
    );
    await conn.commit();
    return {
      statusCode: 200,
      data: { employee: { employeeId, fullName, role, isActive } },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function listAllServiceTypes() {
  const [rows] = await pool.query(
    `SELECT service_type_id, name, description, standard_price,
            estimated_duration_min, interval_km, interval_days, is_active
       FROM service_types
      ORDER BY service_type_id ASC`
  );
  return {
    statusCode: 200,
    data: {
      serviceTypes: rows.map((r) => ({
        serviceTypeId: Number(r.service_type_id),
        name: r.name,
        description: r.description || null,
        standardPrice: String(r.standard_price),
        estimatedDurationMin: r.estimated_duration_min
          ? Number(r.estimated_duration_min)
          : null,
        intervalKm: r.interval_km ? Number(r.interval_km) : null,
        intervalDays: r.interval_days ? Number(r.interval_days) : null,
        isActive: Boolean(r.is_active),
      })),
    },
  };
}

async function upsertServiceType({ serviceTypeId: rawId = null, actorUser, body }) {
  const isUpdate = rawId !== null;
  const serviceTypeId = isUpdate ? parsePositiveIntId(rawId) : null;
  if (isUpdate && !serviceTypeId) {
    return { statusCode: 400, error: 'Invalid serviceTypeId' };
  }

  const name = body && typeof body.name === 'string' ? body.name.trim() : '';
  const description =
    body && typeof body.description === 'string' ? body.description.trim() : null;
  const priceRes = parseMoneyStringToCents(String(body && body.standardPrice));
  if (!name || name.length > 100) {
    return { statusCode: 400, error: 'name is required (1..100 chars)' };
  }
  if (!priceRes.ok) {
    return { statusCode: 400, error: priceRes.error };
  }

  const intervalKm =
    body && body.intervalKm !== undefined && body.intervalKm !== null
      ? Number(body.intervalKm)
      : null;
  const intervalDays =
    body && body.intervalDays !== undefined && body.intervalDays !== null
      ? Number(body.intervalDays)
      : null;
  if (intervalKm !== null && (!Number.isInteger(intervalKm) || intervalKm <= 0)) {
    return { statusCode: 400, error: 'intervalKm must be a positive integer or null' };
  }
  if (intervalDays !== null && (!Number.isInteger(intervalDays) || intervalDays <= 0)) {
    return { statusCode: 400, error: 'intervalDays must be a positive integer or null' };
  }
  const isActive =
    body && Object.hasOwn(body, 'isActive') ? Boolean(body.isActive) : true;

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    let id = serviceTypeId;
    if (isUpdate) {
      const [rows] = await conn.query(
        'SELECT service_type_id FROM service_types WHERE service_type_id = ? FOR UPDATE',
        [serviceTypeId]
      );
      if (rows.length === 0) {
        await conn.rollback();
        return { statusCode: 404, error: 'Service type not found' };
      }
      await conn.query(
        `UPDATE service_types
            SET name = ?, description = ?, standard_price = ?,
                interval_km = ?, interval_days = ?, is_active = ?
          WHERE service_type_id = ?`,
        [
          name,
          description,
          formatScaled2(priceRes.cents),
          intervalKm,
          intervalDays,
          isActive ? 1 : 0,
          serviceTypeId,
        ]
      );
    } else {
      const [ins] = await conn.query(
        `INSERT INTO service_types
           (name, description, standard_price, interval_km, interval_days, is_active)
         VALUES (?, ?, ?, ?, ?, ?)`,
        [
          name,
          description,
          formatScaled2(priceRes.cents),
          intervalKm,
          intervalDays,
          isActive ? 1 : 0,
        ]
      );
      id = Number(ins.insertId);
    }

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, ?, 'service_types', ?, ?)`,
      [
        actorUser.userId,
        isUpdate ? 'SERVICE_TYPE_UPDATED' : 'SERVICE_TYPE_CREATED',
        String(id),
        JSON.stringify({
          name,
          standardPrice: formatScaled2(priceRes.cents),
          intervalKm,
          intervalDays,
          isActive,
        }),
      ]
    );
    await conn.commit();
    return {
      statusCode: isUpdate ? 200 : 201,
      data: {
        serviceType: {
          serviceTypeId: id,
          name,
          description,
          standardPrice: formatScaled2(priceRes.cents),
          intervalKm,
          intervalDays,
          isActive,
        },
      },
    };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      return { statusCode: 409, error: 'Service type name already exists' };
    }
    throw err;
  } finally {
    conn.release();
  }
}

async function listAllParts() {
  const [rows] = await pool.query(
    `SELECT part_id, part_number, name, unit_price, quantity_in_stock, reorder_level, is_active
       FROM spare_parts
      ORDER BY part_id ASC`
  );
  return {
    statusCode: 200,
    data: {
      parts: rows.map((p) => ({
        partId: Number(p.part_id),
        partNumber: p.part_number,
        name: p.name,
        unitPrice: String(p.unit_price),
        quantityInStock: Number(p.quantity_in_stock),
        reorderLevel: Number(p.reorder_level),
        isLowStock:
          Boolean(p.is_active) &&
          Number(p.quantity_in_stock) <= Number(p.reorder_level),
        isActive: Boolean(p.is_active),
      })),
    },
  };
}

async function upsertPart({ partId: rawId = null, actorUser, body }) {
  const isUpdate = rawId !== null;
  const partId = isUpdate ? parsePositiveIntId(rawId) : null;
  if (isUpdate && !partId) return { statusCode: 400, error: 'Invalid partId' };

  const partNumber =
    body && typeof body.partNumber === 'string'
      ? body.partNumber.trim().toUpperCase()
      : '';
  const name = body && typeof body.name === 'string' ? body.name.trim() : '';
  const priceRes = parseMoneyStringToCents(String(body && body.unitPrice));
  const reorderLevel = Number(body && body.reorderLevel);
  const initialStock =
    body && body.quantityInStock !== undefined
      ? Number(body.quantityInStock)
      : 0;
  const isActive =
    body && Object.hasOwn(body, 'isActive') ? Boolean(body.isActive) : true;

  if (!partNumber || partNumber.length > 50) {
    return { statusCode: 400, error: 'partNumber is required (1..50 chars)' };
  }
  if (!name || name.length > 100) {
    return { statusCode: 400, error: 'name is required (1..100 chars)' };
  }
  if (!priceRes.ok) return { statusCode: 400, error: priceRes.error };
  if (!Number.isInteger(reorderLevel) || reorderLevel < 0) {
    return { statusCode: 400, error: 'reorderLevel must be a non-negative integer' };
  }
  if (!isUpdate && (!Number.isInteger(initialStock) || initialStock < 0)) {
    return { statusCode: 400, error: 'quantityInStock must be a non-negative integer' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    let id = partId;
    if (isUpdate) {
      const [rows] = await conn.query(
        'SELECT part_id, quantity_in_stock FROM spare_parts WHERE part_id = ? FOR UPDATE',
        [partId]
      );
      if (rows.length === 0) {
        await conn.rollback();
        return { statusCode: 404, error: 'Spare part not found' };
      }
      await conn.query(
        `UPDATE spare_parts
            SET part_number = ?, name = ?, unit_price = ?, reorder_level = ?, is_active = ?
          WHERE part_id = ?`,
        [
          partNumber,
          name,
          formatScaled2(priceRes.cents),
          reorderLevel,
          isActive ? 1 : 0,
          partId,
        ]
      );
    } else {
      const [ins] = await conn.query(
        `INSERT INTO spare_parts
           (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active)
         VALUES (?, ?, ?, ?, ?, ?)`,
        [
          partNumber,
          name,
          formatScaled2(priceRes.cents),
          initialStock,
          reorderLevel,
          isActive ? 1 : 0,
        ]
      );
      id = Number(ins.insertId);
    }
    const [[saved]] = await conn.query(
      'SELECT part_id, part_number, name, unit_price, quantity_in_stock, reorder_level, is_active FROM spare_parts WHERE part_id = ?',
      [id]
    );
    await conn.commit();
    return {
      statusCode: isUpdate ? 200 : 201,
      data: {
        part: {
          partId: Number(saved.part_id),
          partNumber: saved.part_number,
          name: saved.name,
          unitPrice: String(saved.unit_price),
          quantityInStock: Number(saved.quantity_in_stock),
          reorderLevel: Number(saved.reorder_level),
          isActive: Boolean(saved.is_active),
        },
      },
    };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      return { statusCode: 409, error: 'partNumber already exists' };
    }
    throw err;
  } finally {
    conn.release();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-18: Rule-Based Maintenance Reminders Evaluation
// ─────────────────────────────────────────────────────────────────────────────

async function evaluateMaintenanceReminders({ vehicleId: filterVehicleId = null }) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const params = [];
    let vehFilter = '';
    if (filterVehicleId !== null) {
      vehFilter = 'AND v.vehicle_id = ?';
      params.push(filterVehicleId);
    }

    // Find latest completed/delivered service per (vehicle_id, service_type_id)
    // for service types that have an interval_km or interval_days configured.
    const [rows] = await conn.query(
      `SELECT v.vehicle_id, v.customer_id, v.plate_number, v.make, v.model,
              v.model_year, v.current_odometer_km,
              st.service_type_id, st.name AS service_name,
              st.interval_km, st.interval_days,
              MAX(COALESCE(so.completed_at, so.received_at)) AS last_service_at,
              MAX(so.odometer_in_km) AS last_service_km
         FROM service_order_items soi
         JOIN service_orders so ON so.service_order_id = soi.service_order_id
         JOIN vehicles v ON v.vehicle_id = so.vehicle_id
         JOIN customers c ON c.customer_id = v.customer_id
         JOIN service_types st ON st.service_type_id = soi.service_type_id
        WHERE so.status IN ('COMPLETED', 'DELIVERED')
          AND soi.work_status <> 'CANCELLED'
          AND v.is_active = 1
          AND c.is_active = 1
          AND st.is_active = 1
          AND (st.interval_km IS NOT NULL OR st.interval_days IS NOT NULL)
          ${vehFilter}
        GROUP BY v.vehicle_id, v.customer_id, v.plate_number, v.make, v.model,
                 v.model_year, v.current_odometer_km,
                 st.service_type_id, st.name, st.interval_km, st.interval_days`,
      params
    );

    const nowMs = Date.now();
    const dueReminders = [];

    for (const r of rows) {
      const currentKm = Number(r.current_odometer_km || 0);
      const lastKm = Number(r.last_service_km || 0);
      const lastAt = new Date(r.last_service_at);
      const intervalKm = r.interval_km ? Number(r.interval_km) : null;
      const intervalDays = r.interval_days ? Number(r.interval_days) : null;

      const dueKm = intervalKm !== null ? lastKm + intervalKm : null;
      const dueDateObj =
        intervalDays !== null
          ? new Date(lastAt.getTime() + intervalDays * 86400 * 1000)
          : null;

      const isDueByKm = dueKm !== null && currentKm >= dueKm;
      const isDueByDate = dueDateObj !== null && nowMs >= dueDateObj.getTime();

      if (isDueByKm || isDueByDate) {
        const dueDateStr = dueDateObj
          ? dueDateObj.toISOString().slice(0, 10)
          : null;
        const dedupKey = `reminder:v${r.vehicle_id}:s${r.service_type_id}:d${dueDateStr || 'none'}:k${dueKm || 'none'}`;
        const vehicleLabel = `${r.model_year} ${r.make} ${r.model} (${r.plate_number})`;
        const msg = `Maintenance due: ${r.service_name} is due for your ${vehicleLabel}.`;

        const notif = await createNotificationOnce(conn, {
          customerId: Number(r.customer_id),
          serviceOrderId: null,
          notificationType: 'SERVICE_REMINDER',
          message: msg,
          dedupKey,
        });

        dueReminders.push({
          vehicleId: Number(r.vehicle_id),
          customerId: Number(r.customer_id),
          serviceTypeId: Number(r.service_type_id),
          serviceName: r.service_name,
          dueByKm: isDueByKm,
          dueByDate: isDueByDate,
          dueOdometerKm: dueKm,
          dueDate: dueDateStr,
          notificationCreated: notif.created,
          notificationId: notif.notificationId,
        });
      }
    }

    await conn.commit();
    return {
      statusCode: 200,
      data: {
        evaluatedCount: rows.length,
        dueCount: dueReminders.length,
        reminders: dueReminders,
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
  createNotificationOnce,
  listCustomerNotifications,
  markNotificationRead,
  cancelServiceOrder,
  getAdminOverview,
  listEmployees,
  createEmployee,
  updateEmployee,
  listAllServiceTypes,
  upsertServiceType,
  listAllParts,
  upsertPart,
  evaluateMaintenanceReminders,
};
