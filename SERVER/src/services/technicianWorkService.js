const pool = require('../db/pool');
const { parseUtcDatetimeInput } = require('./serviceOrderService');

/**
 * Phase 3A: FR-09 Technician Work Logs & Service Checklist.
 * - Strictly order-level work logs (`work_logs.technician_id` -> `employees.employee_id`).
 * - Checklist updates tied to stable `service_order_items.item_id`, forward-only
 *   `PLANNED -> IN_PROGRESS -> DONE`, with `CANCELLED` items immutable.
 * - Partial PATCH semantics via `Object.hasOwn` (omitted fields keep DB values).
 * - Lock-first (`service_orders ... FOR UPDATE`) with 403-before-404 authorization.
 * - Zero pricing fields in technician DTOs; zero status transitions or estimate/ETA mutations.
 */

const ALLOWED_TECH_WORK_STATUSES = new Set(['PLANNED', 'IN_PROGRESS', 'DONE']);
const FORBIDDEN_ITEM_FIELDS = ['serviceTypeId', 'quantity', 'priceCharged', 'price_charged', 'service_type_id'];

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

function formatChecklistItemDto(row) {
  return {
    itemId: Number(row.item_id),
    serviceName: row.service_name,
    quantity: String(row.quantity),
    workStatus: row.work_status,
    laborMinutes: row.labor_minutes === null ? null : Number(row.labor_minutes),
    workNotes: row.work_notes || null,
  };
}

function formatWorkLogDto(row) {
  return {
    workLogId: Number(row.work_log_id),
    activityDescription: row.activity_description,
    diagnosticResult: row.diagnostic_result || null,
    workStartedAt: toIsoOrNull(row.work_started_at),
    workEndedAt: toIsoOrNull(row.work_ended_at),
    createdAt: toIsoOrNull(row.created_at),
    technicianName: row.technician_name,
  };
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

function isAllowedForwardTransition(currentStatus, nextStatus) {
  if (nextStatus === currentStatus) return true;
  if (currentStatus === 'PLANNED' && nextStatus === 'IN_PROGRESS') return true;
  if (currentStatus === 'IN_PROGRESS' && nextStatus === 'DONE') return true;
  return false;
}

/**
 * GET /api/v1/technician/orders/:id/work
 * Returns technician-safe order summary, deterministic checklist items (item_id ASC),
 * and order-level work logs (created_at DESC, work_log_id DESC) with ZERO pricing fields.
 */
async function getTechnicianOrderWork(serviceOrderId, user) {
  const conn = await pool.getConnection();
  try {
    // 403-before-404: verify active technician assignment before checking order existence/status.
    const assigned = await isActivelyAssignedTechnician(conn, serviceOrderId, user);
    if (!assigned) {
      return { statusCode: 403, error: 'Access denied' };
    }

    const [orderRows] = await conn.query(
      `SELECT so.service_order_id, so.status, so.received_at,
              so.estimated_completion, so.reported_problem,
              v.plate_number, v.make, v.model, v.model_year
         FROM service_orders so
         JOIN vehicles v ON v.vehicle_id = so.vehicle_id
        WHERE so.service_order_id = ?
        LIMIT 1`,
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      return { statusCode: 403, error: 'Access denied' };
    }
    const order = orderRows[0];

    const [itemRows] = await conn.query(
      `SELECT soi.item_id, st.name AS service_name, soi.quantity,
              soi.work_status, soi.labor_minutes, soi.work_notes
         FROM service_order_items soi
         JOIN service_types st ON st.service_type_id = soi.service_type_id
        WHERE soi.service_order_id = ?
        ORDER BY soi.item_id ASC`,
      [serviceOrderId]
    );

    const [logRows] = await conn.query(
      `SELECT wl.work_log_id, wl.activity_description, wl.diagnostic_result,
              wl.work_started_at, wl.work_ended_at, wl.created_at,
              e.full_name AS technician_name
         FROM work_logs wl
         JOIN employees e ON e.employee_id = wl.technician_id
        WHERE wl.service_order_id = ?
        ORDER BY wl.created_at DESC, wl.work_log_id DESC`,
      [serviceOrderId]
    );

    return {
      statusCode: 200,
      data: {
        order: {
          serviceOrderId: Number(order.service_order_id),
          orderNumber: formatOrderNumber(order.service_order_id, order.received_at),
          status: order.status,
          plateNumber: order.plate_number,
          vehicleName: `${order.model_year} ${order.make} ${order.model}`,
          reportedProblem: order.reported_problem,
          estimatedCompletion: toIsoOrNull(order.estimated_completion),
          canEditWork: order.status === 'IN_SERVICE',
        },
        items: itemRows.map(formatChecklistItemDto),
        workLogs: logRows.map(formatWorkLogDto),
      },
    };
  } finally {
    conn.release();
  }
}

/**
 * PATCH /api/v1/technician/orders/:id/items/:itemId
 * Updates checklist item work_status (strict forward-only PLANNED -> IN_PROGRESS -> DONE),
 * labor_minutes, and/or work_notes using explicit Object.hasOwn partial PATCH semantics.
 */
async function updateChecklistItem(serviceOrderId, itemId, payload, user) {
  const body = payload && typeof payload === 'object' ? payload : {};

  for (const forbidden of FORBIDDEN_ITEM_FIELDS) {
    if (Object.hasOwn(body, forbidden)) {
      return {
        statusCode: 400,
        code: 'FORBIDDEN_ITEM_FIELD',
        error: `Field '${forbidden}' cannot be modified by a technician`,
      };
    }
  }

  const hasWorkStatus = Object.hasOwn(body, 'workStatus');
  const hasLaborMinutes = Object.hasOwn(body, 'laborMinutes');
  const hasWorkNotes = Object.hasOwn(body, 'workNotes');

  if (!hasWorkStatus && !hasLaborMinutes && !hasWorkNotes) {
    return {
      statusCode: 400,
      error: 'At least one of workStatus, laborMinutes, or workNotes must be provided',
    };
  }

  let parsedWorkStatus;
  if (hasWorkStatus) {
    if (body.workStatus === null || typeof body.workStatus !== 'string') {
      return {
        statusCode: 400,
        code: 'INVALID_WORK_STATUS',
        error: 'workStatus must be one of PLANNED, IN_PROGRESS, or DONE',
      };
    }
    parsedWorkStatus = body.workStatus.trim().toUpperCase();
    if (!ALLOWED_TECH_WORK_STATUSES.has(parsedWorkStatus)) {
      return {
        statusCode: 400,
        code: 'INVALID_WORK_STATUS',
        error: 'workStatus must be one of PLANNED, IN_PROGRESS, or DONE',
      };
    }
  }

  let parsedLaborMinutes;
  if (hasLaborMinutes) {
    if (body.laborMinutes === null) {
      parsedLaborMinutes = null;
    } else if (
      typeof body.laborMinutes === 'number' &&
      Number.isInteger(body.laborMinutes) &&
      body.laborMinutes >= 0 &&
      body.laborMinutes <= 100000
    ) {
      parsedLaborMinutes = body.laborMinutes;
    } else {
      return {
        statusCode: 400,
        error: 'laborMinutes must be null or an integer between 0 and 100000',
      };
    }
  }

  let parsedWorkNotes;
  if (hasWorkNotes) {
    if (body.workNotes === null) {
      parsedWorkNotes = null;
    } else if (typeof body.workNotes === 'string') {
      const trimmed = body.workNotes.trim();
      if (trimmed.length > 2000) {
        return {
          statusCode: 400,
          error: 'workNotes exceeds 2000 characters',
        };
      }
      parsedWorkNotes = trimmed.length === 0 ? null : trimmed;
    } else {
      return {
        statusCode: 400,
        error: 'workNotes must be null or a string',
      };
    }
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Safeguard 2: Lock service_orders FIRST, then enforce 403-before-404 active assignment check.
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status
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
        code: 'ORDER_NOT_IN_SERVICE',
        error: `Checklist items can only be updated while order is IN_SERVICE (current: ${orderRows[0].status})`,
      };
    }

    // Cross-order ownership check under item row lock.
    const [itemRows] = await conn.query(
      `SELECT soi.item_id, st.name AS service_name, soi.quantity,
              soi.work_status, soi.labor_minutes, soi.work_notes
         FROM service_order_items soi
         JOIN service_types st ON st.service_type_id = soi.service_type_id
        WHERE soi.item_id = ?
          AND soi.service_order_id = ?
        FOR UPDATE`,
      [itemId, serviceOrderId]
    );
    if (itemRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service checklist item not found on this order' };
    }
    const existing = itemRows[0];

    // Reject ANY update (including notes-only or labor-only) to an already CANCELLED item.
    if (existing.work_status === 'CANCELLED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CANCELLED_ITEM_IMMUTABLE',
        error: 'Cancelled service items cannot be updated',
      };
    }

    // Strict forward-only transition enforcement (PLANNED -> IN_PROGRESS -> DONE).
    const nextWorkStatus = hasWorkStatus ? parsedWorkStatus : existing.work_status;
    if (!isAllowedForwardTransition(existing.work_status, nextWorkStatus)) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_WORK_STATUS_TRANSITION',
        error: `Invalid checklist status transition from ${existing.work_status} to ${nextWorkStatus} (only forward PLANNED -> IN_PROGRESS -> DONE is allowed)`,
      };
    }

    const nextLaborMinutes = hasLaborMinutes
      ? parsedLaborMinutes
      : existing.labor_minutes;
    const nextWorkNotes = hasWorkNotes ? parsedWorkNotes : existing.work_notes;

    await conn.query(
      `UPDATE service_order_items
          SET work_status = ?,
              labor_minutes = ?,
              work_notes = ?
        WHERE item_id = ? AND service_order_id = ?`,
      [nextWorkStatus, nextLaborMinutes, nextWorkNotes, itemId, serviceOrderId]
    );

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'CHECKLIST_ITEM_UPDATED', 'service_order_items', ?, ?)`,
      [
        user.userId,
        String(itemId),
        JSON.stringify({
          serviceOrderId,
          itemId,
          workStatus: nextWorkStatus,
          laborMinutes: nextLaborMinutes,
          hasWorkNotes: nextWorkNotes !== null,
        }),
      ]
    );

    await conn.commit();

    return {
      statusCode: 200,
      data: {
        item: formatChecklistItemDto({
          item_id: existing.item_id,
          service_name: existing.service_name,
          quantity: existing.quantity,
          work_status: nextWorkStatus,
          labor_minutes: nextLaborMinutes,
          work_notes: nextWorkNotes,
        }),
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
 * POST /api/v1/technician/orders/:id/work-logs
 * Appends an order-level technician work log (`work_logs.technician_id = user.employeeId`).
 */
async function addOrderWorkLog(serviceOrderId, payload, user) {
  const body = payload && typeof payload === 'object' ? payload : {};

  if (typeof body.activityDescription !== 'string') {
    return { statusCode: 400, error: 'activityDescription is required' };
  }
  const activityDescription = body.activityDescription.trim();
  if (activityDescription.length === 0 || activityDescription.length > 2000) {
    return {
      statusCode: 400,
      error: 'activityDescription must be 1 to 2000 characters',
    };
  }

  let diagnosticResult = null;
  if (Object.hasOwn(body, 'diagnosticResult') && body.diagnosticResult !== null) {
    if (typeof body.diagnosticResult !== 'string') {
      return { statusCode: 400, error: 'diagnosticResult must be a string or null' };
    }
    const trimmed = body.diagnosticResult.trim();
    if (trimmed.length > 2000) {
      return { statusCode: 400, error: 'diagnosticResult exceeds 2000 characters' };
    }
    diagnosticResult = trimmed.length === 0 ? null : trimmed;
  }

  const startedParsed = parseUtcDatetimeInput(body.workStartedAt);
  if (!startedParsed.ok) {
    return { statusCode: 400, error: `workStartedAt: ${startedParsed.error}` };
  }
  const endedParsed = parseUtcDatetimeInput(body.workEndedAt);
  if (!endedParsed.ok) {
    return { statusCode: 400, error: `workEndedAt: ${endedParsed.error}` };
  }
  if (startedParsed.mysqlUtc && endedParsed.mysqlUtc) {
    if (new Date(body.workEndedAt).getTime() < new Date(body.workStartedAt).getTime()) {
      return {
        statusCode: 400,
        error: 'workEndedAt cannot be earlier than workStartedAt',
      };
    }
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Safeguard 2: Lock service_orders FIRST, then enforce 403-before-404 active assignment check.
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status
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
        code: 'ORDER_NOT_IN_SERVICE',
        error: `Work logs can only be added while order is IN_SERVICE (current: ${orderRows[0].status})`,
      };
    }

    const [insRes] = await conn.query(
      `INSERT INTO work_logs
        (service_order_id, technician_id, work_started_at, work_ended_at,
         activity_description, diagnostic_result)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [
        serviceOrderId,
        user.employeeId,
        startedParsed.mysqlUtc,
        endedParsed.mysqlUtc,
        activityDescription,
        diagnosticResult,
      ]
    );
    const workLogId = Number(insRes.insertId);

    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'WORK_LOG_ADDED', 'work_logs', ?, ?)`,
      [
        user.userId,
        String(workLogId),
        JSON.stringify({
          serviceOrderId,
          workLogId,
          technicianId: user.employeeId,
        }),
      ]
    );

    const [logRows] = await conn.query(
      `SELECT wl.work_log_id, wl.activity_description, wl.diagnostic_result,
              wl.work_started_at, wl.work_ended_at, wl.created_at,
              e.full_name AS technician_name
         FROM work_logs wl
         JOIN employees e ON e.employee_id = wl.technician_id
        WHERE wl.work_log_id = ?
        LIMIT 1`,
      [workLogId]
    );

    await conn.commit();

    return {
      statusCode: 201,
      data: {
        workLog: formatWorkLogDto(logRows[0]),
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
  getTechnicianOrderWork,
  updateChecklistItem,
  addOrderWorkLog,
};
