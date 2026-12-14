const pool = require('../db/pool');
const { randomUUID } = require('node:crypto');
const { createNotificationOnce } = require('./workshopOpsService');

function formatOrderNumber(serviceOrderId, receivedAt) {
  const year = receivedAt
    ? new Date(receivedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `SO-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

function formatAppointmentNumber(appointmentId, requestedDatetime) {
  const year = requestedDatetime
    ? new Date(requestedDatetime).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `APT-${year}-${String(appointmentId).padStart(4, '0')}`;
}

function toIsoOrNull(val) {
  if (!val) return null;
  const d = val instanceof Date ? val : new Date(val);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function buildCustomerSafeSummary(status, waitingPartName) {
  switch (status) {
    case 'PENDING':
      return 'Your vehicle is checked in and queued for service.';
    case 'IN_SERVICE':
      return 'A technician is actively working on your vehicle.';
    case 'WAITING_FOR_PARTS':
      return waitingPartName
        ? `Waiting on ${waitingPartName.toLowerCase()} (out of stock).`
        : 'Paused while waiting for a required replacement part.';
    case 'COMPLETED':
      return 'Service is complete and your vehicle is ready for pickup.';
    case 'DELIVERED':
      return 'Your vehicle has been delivered.';
    case 'CANCELLED':
      return 'This service order was cancelled before completion.';
    default:
      return 'Service order status updated.';
  }
}

async function fetchWaitingPartName(serviceOrderId) {
  const [rows] = await pool.query(
    `SELECT sp.name
       FROM part_usage pu
       JOIN spare_parts sp ON sp.part_id = pu.part_id
      WHERE pu.service_order_id = ?
        AND pu.status = 'UNAVAILABLE'
      ORDER BY pu.requested_at DESC
      LIMIT 1`,
    [serviceOrderId]
  );
  return rows.length > 0 ? rows[0].name : null;
}

/**
 * Strictly customer-facing DTO. Never exposes internal diagnostic_notes,
 * inspection_findings, work_logs, or part_usage.notes.
 */
async function toCustomerOrderDto(orderRow) {
  const waitingPartName =
    orderRow.status === 'WAITING_FOR_PARTS'
      ? await fetchWaitingPartName(orderRow.service_order_id)
      : null;

  return {
    serviceOrderId: Number(orderRow.service_order_id),
    orderNumber: formatOrderNumber(
      orderRow.service_order_id,
      orderRow.received_at
    ),
    status: orderRow.status,
    estimatedCompletion: toIsoOrNull(orderRow.estimated_completion),
    statusSummary: buildCustomerSafeSummary(orderRow.status, waitingPartName),
    waitingReasonLabel: waitingPartName
      ? `${waitingPartName} (out of stock)`
      : null,
    cancellationReason:
      orderRow.status === 'CANCELLED'
        ? orderRow.cancellation_reason || null
        : null,
  };
}

async function getCustomerHome(userId) {
  const [customers] = await pool.query(
    `SELECT customer_id
       FROM customers
      WHERE user_id = ? AND is_active = 1
      LIMIT 1`,
    [userId]
  );

  if (customers.length === 0) {
    return { statusCode: 403, error: 'Active customer profile not found' };
  }
  const customerId = Number(customers[0].customer_id);

  const [vehicles] = await pool.query(
    `SELECT vehicle_id, plate_number, make, model, model_year, current_odometer_km
       FROM vehicles
      WHERE customer_id = ? AND is_active = 1
      ORDER BY vehicle_id ASC
      LIMIT 1`,
    [customerId]
  );

  const vehicle =
    vehicles.length > 0
      ? {
          vehicleId: Number(vehicles[0].vehicle_id),
          plateNumber: vehicles[0].plate_number,
          make: vehicles[0].make,
          model: vehicles[0].model,
          modelYear: Number(vehicles[0].model_year),
          currentOdometerKm: Number(vehicles[0].current_odometer_km || 0),
        }
      : null;

  const [orders] = await pool.query(
    `SELECT service_order_id, status, received_at, estimated_completion, cancellation_reason
       FROM service_orders
      WHERE customer_id = ? AND is_archived = 0
      ORDER BY received_at DESC, service_order_id DESC
      LIMIT 1`,
    [customerId]
  );

  const activeOrder =
    orders.length > 0 ? await toCustomerOrderDto(orders[0]) : null;

  let upcomingAppointment = null;
  if (!activeOrder && vehicle) {
    const [appts] = await pool.query(
      `SELECT appointment_id, requested_datetime, problem_description
         FROM appointments
        WHERE customer_id = ? AND status = 'BOOKED'
        ORDER BY requested_datetime ASC
        LIMIT 1`,
      [customerId]
    );
    if (appts.length > 0) {
      const appt = appts[0];
      const [svcRows] = await pool.query(
        `SELECT st.name
           FROM appointment_services aps
           JOIN service_types st ON st.service_type_id = aps.service_type_id
          WHERE aps.appointment_id = ?`,
        [appt.appointment_id]
      );
      upcomingAppointment = {
        appointmentId: Number(appt.appointment_id),
        appointmentNumber: formatAppointmentNumber(
          appt.appointment_id,
          appt.requested_datetime
        ),
        requestedDateTime: toIsoOrNull(appt.requested_datetime),
        requestedServices: svcRows.map((r) => r.name),
      };
    }
  }

  return {
    statusCode: 200,
    data: {
      vehicle,
      activeOrder,
      upcomingAppointment,
    },
  };
}

/**
 * Shared exact-latest-revision approval check (Phase 2C).
 * Returns true ONLY if:
 *   1. service_orders.estimate_approved === 1, AND
 *   2. a latest estimate_revisions row exists for this order, AND
 *   3. estimate_decisions has an APPROVED row bound to that exact latest revision_id.
 */
async function isLatestEstimateApproved(conn, serviceOrderId, estimateApprovedFlag) {
  if (Number(estimateApprovedFlag) !== 1) {
    return false;
  }
  const [revRows] = await conn.query(
    `SELECT revision_id
       FROM estimate_revisions
      WHERE service_order_id = ?
      ORDER BY version_number DESC
      LIMIT 1`,
    [serviceOrderId]
  );
  if (revRows.length === 0) {
    return false;
  }
  const latestRevisionId = Number(revRows[0].revision_id);
  const [decRows] = await conn.query(
    `SELECT decision_id
       FROM estimate_decisions
      WHERE service_order_id = ?
        AND revision_id = ?
        AND decision = 'APPROVED'
      LIMIT 1`,
    [serviceOrderId, latestRevisionId]
  );
  return decRows.length > 0;
}

async function getOrderByIdForUser(serviceOrderId, user) {
  const [orders] = await pool.query(
    `SELECT so.service_order_id, so.customer_id, so.status, so.received_at,
            so.estimated_completion, so.cancellation_reason, so.reported_problem,
            so.estimate_approved,
            v.plate_number, v.make, v.model, v.model_year
       FROM service_orders so
       JOIN vehicles v ON v.vehicle_id = so.vehicle_id
      WHERE so.service_order_id = ?
      LIMIT 1`,
    [serviceOrderId]
  );

  if (orders.length === 0) {
    return { statusCode: 404, error: 'Service order not found' };
  }

  const order = orders[0];

  if (user.role === 'CUSTOMER') {
    if (!user.customerId || Number(order.customer_id) !== Number(user.customerId)) {
      return { statusCode: 403, error: 'Access denied' };
    }
    return {
      statusCode: 200,
      data: await toCustomerOrderDto(order),
    };
  }

  if (user.role === 'TECHNICIAN') {
    if (!user.employeeId) {
      return { statusCode: 403, error: 'Access denied' };
    }
    const [assignments] = await pool.query(
      `SELECT assignment_id
         FROM technician_assignments
        WHERE service_order_id = ?
          AND technician_id = ?
          AND unassigned_at IS NULL
        LIMIT 1`,
      [serviceOrderId, user.employeeId]
    );
    if (assignments.length === 0) {
      return { statusCode: 403, error: 'Access denied' };
    }
    const estimateApproved = await isLatestEstimateApproved(
      pool,
      serviceOrderId,
      order.estimate_approved
    );
    return {
      statusCode: 200,
      data: {
        serviceOrderId: Number(order.service_order_id),
        orderNumber: formatOrderNumber(order.service_order_id, order.received_at),
        status: order.status,
        plateNumber: order.plate_number,
        vehicleName: `${order.model_year} ${order.make} ${order.model}`,
        reportedProblem: order.reported_problem,
        estimatedCompletion: toIsoOrNull(order.estimated_completion),
        estimateApproved,
        allowedNextStatuses:
          order.status === 'PENDING' && estimateApproved ? ['IN_SERVICE'] : [],
      },
    };
  }

  return { statusCode: 403, error: 'Access denied' };
}

async function getTechnicianAssignedOrders(user) {
  if (!user.employeeId) {
    return { statusCode: 403, error: 'Active technician profile not found' };
  }

  const [rows] = await pool.query(
    `SELECT so.service_order_id, so.status, so.received_at, so.estimated_completion,
            so.reported_problem, so.estimate_approved,
            v.plate_number, v.make, v.model, v.model_year
       FROM technician_assignments ta
       JOIN service_orders so ON so.service_order_id = ta.service_order_id
       JOIN vehicles v ON v.vehicle_id = so.vehicle_id
      WHERE ta.technician_id = ?
        AND ta.unassigned_at IS NULL
        AND so.is_archived = 0
      ORDER BY so.received_at DESC, so.service_order_id DESC`,
    [user.employeeId]
  );

  const orders = [];
  for (const row of rows) {
    const estimateApproved = await isLatestEstimateApproved(
      pool,
      Number(row.service_order_id),
      row.estimate_approved
    );
    orders.push({
      serviceOrderId: Number(row.service_order_id),
      orderNumber: formatOrderNumber(row.service_order_id, row.received_at),
      status: row.status,
      plateNumber: row.plate_number,
      vehicleName: `${row.model_year} ${row.make} ${row.model}`,
      reportedProblem: row.reported_problem,
      estimatedCompletion: toIsoOrNull(row.estimated_completion),
      estimateApproved,
      allowedNextStatuses:
        row.status === 'PENDING' && estimateApproved ? ['IN_SERVICE'] : [],
    });
  }

  return {
    statusCode: 200,
    data: { orders },
  };
}

/**
 * Phase 2C write endpoint: ONLY PENDING -> IN_SERVICE by an actively assigned
 * technician, gated on approval of the exact latest estimate revision (SRS Table 3).
 * Uses a SINGLE app-owned transaction (does NOT call sp_change_service_order_status,
 * which issues its own START TRANSACTION/COMMIT) and serializes on
 * `service_orders ... FOR UPDATE` alongside PUT /estimate, POST /estimate/decision,
 * and PUT /assignment. History and the owner notification commit together.
 */
async function startAssignedOrder(serviceOrderId, newStatus, user) {
  if (newStatus !== 'IN_SERVICE') {
    return {
      statusCode: 400,
      error: 'Only transitioning PENDING to IN_SERVICE is supported',
    };
  }

  if (!user.employeeId) {
    return { statusCode: 403, error: 'Access denied' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock the service_orders row FOR UPDATE (shared lock across assignment, estimate, decision, start).
    const [orderRows] = await conn.query(
      `SELECT service_order_id, customer_id, status, estimate_approved
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const order = orderRows[0];

    // 2. Verify calling technician's active assignment FIRST (403 without leaking order status or approval).
    const [assignRows] = await conn.query(
      `SELECT ta.assignment_id
         FROM technician_assignments ta
         JOIN employees e ON e.employee_id = ta.technician_id
        WHERE ta.service_order_id = ?
          AND ta.technician_id = ?
          AND ta.unassigned_at IS NULL
          AND e.is_active = 1
          AND e.employee_role = 'TECHNICIAN'
        LIMIT 1`,
      [serviceOrderId, user.employeeId]
    );
    if (assignRows.length === 0) {
      await conn.rollback();
      return {
        statusCode: 403,
        error: 'Only the currently assigned technician may start this order',
      };
    }

    // 3. Verify order is currently PENDING.
    if (order.status !== 'PENDING') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVALID_STATUS_TRANSITION',
        error: `Order cannot be started from status ${order.status}`,
      };
    }

    // 4. Verify customer approval of the exact latest estimate revision (SRS Table 3).
    const approved = await isLatestEstimateApproved(
      conn,
      serviceOrderId,
      order.estimate_approved
    );
    if (!approved) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ESTIMATE_NOT_APPROVED',
        error:
          'Customer approval on the latest price estimate is required before starting service.',
      };
    }

    // 5. Transition status PENDING -> IN_SERVICE and insert exactly one status_history row.
    await conn.query(
      `UPDATE service_orders
          SET status = 'IN_SERVICE'
        WHERE service_order_id = ?`,
      [serviceOrderId]
    );
    await conn.query(
      `INSERT INTO status_history
        (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, 'PENDING', 'IN_SERVICE', ?, NULL)`,
      [serviceOrderId, user.userId]
    );

    await createNotificationOnce(conn, {
      customerId: order.customer_id,
      serviceOrderId,
      notificationType: 'STATUS_CHANGED',
      message: 'Your vehicle is now in service.',
      dedupKey: 'status:' + serviceOrderId + ':IN_SERVICE:start',
    });

    // 6. Read back updated technician-safe order summary inside the transaction before commit.
    const [updatedRows] = await conn.query(
      `SELECT so.service_order_id, so.status, so.received_at,
              so.estimated_completion, so.reported_problem,
              v.plate_number, v.make, v.model, v.model_year
         FROM service_orders so
         JOIN vehicles v ON v.vehicle_id = so.vehicle_id
        WHERE so.service_order_id = ?
        LIMIT 1`,
      [serviceOrderId]
    );

    await conn.commit();

    const updated = updatedRows[0];
    return {
      statusCode: 200,
      data: {
        serviceOrderId: Number(updated.service_order_id),
        orderNumber: formatOrderNumber(
          updated.service_order_id,
          updated.received_at
        ),
        status: updated.status,
        plateNumber: updated.plate_number,
        vehicleName: `${updated.model_year} ${updated.make} ${updated.model}`,
        reportedProblem: updated.reported_problem,
        estimatedCompletion: toIsoOrNull(updated.estimated_completion),
        estimateApproved: true,
        allowedNextStatuses: [],
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

const ISO_TZ_REGEX =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?(?:Z|[+-]\d{2}:\d{2})$/;

/**
 * Parses an ISO-8601 timestamp with an explicit timezone (Z or ±HH:MM) into
 * MySQL UTC DATETIME format (`YYYY-MM-DD HH:MM:SS`).
 * Rejects timezone-less strings so ambiguous local times are never stored.
 */
function parseUtcDatetimeInput(raw) {
  if (raw === null || raw === undefined || raw === '') {
    return { ok: true, mysqlUtc: null };
  }
  if (typeof raw !== 'string' || !ISO_TZ_REGEX.test(raw.trim())) {
    return {
      ok: false,
      error:
        'estimatedCompletion must be ISO-8601 with an explicit timezone (Z or ±HH:MM)',
    };
  }
  const d = new Date(raw.trim());
  if (Number.isNaN(d.getTime())) {
    return { ok: false, error: 'estimatedCompletion is not a valid datetime' };
  }
  const pad = (n) => String(n).padStart(2, '0');
  const mysqlUtc = `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(
    d.getUTCDate()
  )} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(
    d.getUTCSeconds()
  )}`;
  return { ok: true, mysqlUtc };
}

function toAdvisorOrderDto(row) {
  return {
    serviceOrderId: Number(row.service_order_id),
    orderNumber: formatOrderNumber(row.service_order_id, row.received_at),
    status: row.status,
    customerId: Number(row.customer_id),
    customerName: row.customer_name,
    vehicleId: Number(row.vehicle_id),
    plateNumber: row.plate_number,
    vehicleName: `${row.model_year} ${row.make} ${row.model}`,
    odometerInKm: Number(row.odometer_in_km),
    reportedProblem: row.reported_problem,
    estimateApproved:
      row.estimate_approved === null ? null : Boolean(row.estimate_approved),
    estimatedCompletion: toIsoOrNull(row.estimated_completion),
    receivedAt: toIsoOrNull(row.received_at),
    finalCost:
      row.final_cost === null || row.final_cost === undefined
        ? null
        : String(row.final_cost),
    deliveredAt: toIsoOrNull(row.delivered_at),
    deliveredTo: row.delivered_to || null,
    invoiceSummary: row.invoice_id
      ? {
          invoiceId: Number(row.invoice_id),
          invoiceNumber: row.invoice_number,
          paymentStatus: row.invoice_payment_status,
          totalAmount: String(row.invoice_total_amount),
        }
      : null,
    assignedTechnician: row.assigned_technician_id
      ? {
          employeeId: Number(row.assigned_technician_id),
          fullName: row.assigned_technician_name,
          username: row.assigned_technician_username || null,
          assignedAt: toIsoOrNull(row.assigned_technician_at),
        }
      : null,
  };
}

async function fetchAdvisorOrderRow(conn, serviceOrderId) {
  const [rows] = await conn.query(
    `SELECT so.service_order_id, so.status, so.customer_id, so.vehicle_id,
            so.odometer_in_km, so.reported_problem, so.estimate_approved,
            so.estimated_completion, so.received_at,
            so.final_cost, so.delivered_at, so.delivered_to,
            inv.invoice_id, inv.invoice_number,
            inv.payment_status AS invoice_payment_status,
            inv.total_amount AS invoice_total_amount,
            c.full_name AS customer_name,
            v.plate_number, v.make, v.model, v.model_year,
            ta.technician_id AS assigned_technician_id,
            te.full_name AS assigned_technician_name,
            tu.username AS assigned_technician_username,
            ta.assigned_at AS assigned_technician_at
       FROM service_orders so
       JOIN customers c ON c.customer_id = so.customer_id
       JOIN vehicles v ON v.vehicle_id = so.vehicle_id
       LEFT JOIN invoices inv ON inv.service_order_id = so.service_order_id
       LEFT JOIN technician_assignments ta
         ON ta.service_order_id = so.service_order_id AND ta.unassigned_at IS NULL
       LEFT JOIN employees te ON te.employee_id = ta.technician_id
       LEFT JOIN users tu ON tu.user_id = te.user_id
      WHERE so.service_order_id = ?
      ORDER BY ta.assignment_id DESC
      LIMIT 1`,
    [serviceOrderId]
  );
  return rows.length > 0 ? rows[0] : null;
}

async function getAdvisorIntakeOptions() {
  const [customers] = await pool.query(
    `SELECT c.customer_id, c.full_name, c.phone, c.email, c.address, u.username
       FROM customers c
       LEFT JOIN users u ON u.user_id = c.user_id
      WHERE c.is_active = 1
        AND (u.username IS NULL OR u.username NOT LIKE 'test_%')
      ORDER BY c.customer_id ASC`
  );
  const [vehicles] = await pool.query(
    `SELECT vehicle_id, customer_id, plate_number, make, model, model_year, current_odometer_km
       FROM vehicles
      WHERE is_active = 1
      ORDER BY vehicle_id ASC`
  );

  const vehiclesByCustomer = new Map();
  for (const v of vehicles) {
    const cid = Number(v.customer_id);
    if (!vehiclesByCustomer.has(cid)) vehiclesByCustomer.set(cid, []);
    vehiclesByCustomer.get(cid).push({
      vehicleId: Number(v.vehicle_id),
      plateNumber: v.plate_number,
      make: v.make,
      model: v.model,
      modelYear: Number(v.model_year),
      currentOdometerKm: Number(v.current_odometer_km || 0),
    });
  }

  return {
    statusCode: 200,
    data: {
      customers: customers
        .map((c) => ({
          customerId: Number(c.customer_id),
          fullName: c.full_name,
          phone: c.phone, email: c.email, address: c.address,
          username: c.username || null,
          vehicles: vehiclesByCustomer.get(Number(c.customer_id)) || [],
        }))
        .filter((c) => c.vehicles.length > 0),
    },
  };
}

async function getAdvisorOrders() {
  const [rows] = await pool.query(
    `SELECT so.service_order_id, so.status, so.customer_id, so.vehicle_id,
            so.odometer_in_km, so.reported_problem, so.estimate_approved,
            so.estimated_completion, so.received_at,
            so.final_cost, so.delivered_at, so.delivered_to,
            inv.invoice_id, inv.invoice_number,
            inv.payment_status AS invoice_payment_status,
            inv.total_amount AS invoice_total_amount,
            c.full_name AS customer_name,
            v.plate_number, v.make, v.model, v.model_year,
            ta.technician_id AS assigned_technician_id,
            te.full_name AS assigned_technician_name,
            tu.username AS assigned_technician_username,
            ta.assigned_at AS assigned_technician_at
       FROM service_orders so
       JOIN customers c ON c.customer_id = so.customer_id
       LEFT JOIN users u ON u.user_id = c.user_id
       JOIN vehicles v ON v.vehicle_id = so.vehicle_id
       LEFT JOIN invoices inv ON inv.service_order_id = so.service_order_id
       LEFT JOIN technician_assignments ta
         ON ta.assignment_id = (
           SELECT MAX(ta2.assignment_id)
             FROM technician_assignments ta2
            WHERE ta2.service_order_id = so.service_order_id
              AND ta2.unassigned_at IS NULL
         )
       LEFT JOIN employees te ON te.employee_id = ta.technician_id
       LEFT JOIN users tu ON tu.user_id = te.user_id
      WHERE so.is_archived = 0
        AND (u.username IS NULL OR u.username NOT LIKE 'test_%')
      ORDER BY so.service_order_id DESC`
  );

  return {
    statusCode: 200,
    data: {
      orders: rows.map(toAdvisorOrderDto),
    },
  };
}

/**
 * FR-08: Return active TECHNICIAN employees/users for advisor assignment picker.
 * Clean query with zero test_% or NODE_ENV special-casing.
 */
async function getActiveTechnicians() {
  const [rows] = await pool.query(
    `SELECT e.employee_id, u.user_id, u.username, e.full_name
       FROM employees e
       JOIN users u ON u.user_id = e.user_id
      WHERE e.is_active = 1
        AND e.employee_role = 'TECHNICIAN'
        AND u.is_active = 1
        AND u.role = 'TECHNICIAN'
      ORDER BY e.employee_id ASC`
  );

  return {
    statusCode: 200,
    data: {
      technicians: rows.map((r) => ({
        employeeId: Number(r.employee_id),
        userId: Number(r.user_id),
        username: r.username,
        fullName: r.full_name,
      })),
    },
  };
}

/**
 * FR-08: Assign or reassign an active technician to a PENDING service order.
 * Enforces single active assignment per order under `service_orders ... FOR UPDATE`.
 * Never modifies status, estimated_completion, or estimate_approved.
 */
async function assignTechnicianToOrder(serviceOrderId, payload, user) {
  if (!user.employeeId) {
    return { statusCode: 403, error: 'Active service advisor profile required' };
  }

  const technicianId = Number(payload.technicianId);
  if (!Number.isInteger(technicianId) || technicianId <= 0) {
    return { statusCode: 400, error: 'Valid technicianId is required' };
  }

  const notes =
    payload.notes !== undefined &&
    payload.notes !== null &&
    String(payload.notes).trim().length > 0
      ? String(payload.notes).trim()
      : null;
  if (notes && notes.length > 500) {
    return { statusCode: 400, error: 'notes exceeds 500 characters' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock the service_orders row FOR UPDATE (same lock used by start/estimate/decision).
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    if (orderRows[0].status !== 'PENDING') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_PENDING',
        error: `Technician assignment is only allowed while order is PENDING (current: ${orderRows[0].status})`,
      };
    }

    // 2. Validate target technician is an active TECHNICIAN employee + user.
    const [techRows] = await conn.query(
      `SELECT e.employee_id, e.full_name, u.username
         FROM employees e
         JOIN users u ON u.user_id = e.user_id
        WHERE e.employee_id = ?
          AND e.is_active = 1
          AND e.employee_role = 'TECHNICIAN'
          AND u.is_active = 1
          AND u.role = 'TECHNICIAN'
        LIMIT 1`,
      [technicianId]
    );
    if (techRows.length === 0) {
      await conn.rollback();
      return {
        statusCode: 400,
        code: 'INVALID_TECHNICIAN',
        error: 'Target technician must be an active TECHNICIAN employee',
      };
    }

    // 3. Inspect current active assignment(s) under the order lock.
    const [activeRows] = await conn.query(
      `SELECT assignment_id, technician_id
         FROM technician_assignments
        WHERE service_order_id = ?
          AND unassigned_at IS NULL
        FOR UPDATE`,
      [serviceOrderId]
    );

    const alreadySameSingle =
      activeRows.length === 1 &&
      Number(activeRows[0].technician_id) === technicianId;

    if (!alreadySameSingle) {
      if (activeRows.length > 0) {
        // GREATEST(assigned_at, CURRENT_TIMESTAMP) guarantees chk_assignment_dates
        // even when assigned & reassigned within the same second.
        await conn.query(
          `UPDATE technician_assignments
              SET unassigned_at = GREATEST(assigned_at, CURRENT_TIMESTAMP)
            WHERE service_order_id = ?
              AND unassigned_at IS NULL`,
          [serviceOrderId]
        );
      }

      const [insRes] = await conn.query(
        `INSERT INTO technician_assignments
          (service_order_id, technician_id, assigned_by, assignment_notes)
         VALUES (?, ?, ?, ?)`,
        [serviceOrderId, technicianId, user.employeeId, notes]
      );

      await conn.query(
        `INSERT INTO audit_logs
          (user_id, action, entity_name, entity_id, new_values)
         VALUES (?, 'TECHNICIAN_ASSIGNED', 'technician_assignments', ?, ?)`,
        [
          user.userId,
          String(insRes.insertId),
          JSON.stringify({
            serviceOrderId,
            technicianId,
            previousTechnicianIds: activeRows.map((r) => Number(r.technician_id)),
          }),
        ]
      );
    }

    const updatedOrder = await fetchAdvisorOrderRow(conn, serviceOrderId);
    await conn.commit();

    return {
      statusCode: 200,
      data: toAdvisorOrderDto(updatedOrder),
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * Phase 2A: Minimal Service Advisor walk-in intake (FR-04, FR-05, FR-16).
 * Validates vehicle ownership and mileage inside the same transaction as order,
 * status_history, and vehicle_mileage_history writes. Protects against double
 * submissions via Idempotency-Key stored in audit_logs under the vehicle lock.
 * Leaves estimate_approved = NULL and defers FR-12 notifications.
 */
async function createPendingServiceOrder(payload, user, idempotencyKey) {
  if (!user.employeeId) {
    return { statusCode: 403, error: 'Active service advisor profile required' };
  }

  const customerId = Number(payload.customerId);
  const vehicleId = Number(payload.vehicleId);
  const odometerInKm = Number(payload.odometerInKm);
  const reportedProblem = String(payload.reportedProblem || '').trim();
  const inspectionFindings =
    payload.inspectionFindings !== undefined &&
    payload.inspectionFindings !== null &&
    String(payload.inspectionFindings).trim().length > 0
      ? String(payload.inspectionFindings).trim()
      : null;

  if (!Number.isInteger(customerId) || customerId <= 0) {
    return { statusCode: 400, error: 'Valid customerId is required' };
  }
  if (!Number.isInteger(vehicleId) || vehicleId <= 0) {
    return { statusCode: 400, error: 'Valid vehicleId is required' };
  }
  if (!Number.isInteger(odometerInKm) || odometerInKm < 0) {
    return { statusCode: 400, error: 'odometerInKm must be a non-negative integer' };
  }
  if (reportedProblem.length === 0) {
    return { statusCode: 400, error: 'reportedProblem is required' };
  }

  const etaParsed = parseUtcDatetimeInput(payload.estimatedCompletion);
  if (!etaParsed.ok) {
    return { statusCode: 400, error: etaParsed.error };
  }

  const trimmedKey =
    idempotencyKey && String(idempotencyKey).trim().length > 0
      ? String(idempotencyKey).trim().slice(0, 80)
      : null;

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock the vehicle row so concurrent double-taps serialize cleanly.
    const [vehicleRows] = await conn.query(
      `SELECT vehicle_id, customer_id, plate_number, make, model, model_year,
              current_odometer_km, is_active
         FROM vehicles
        WHERE vehicle_id = ?
        FOR UPDATE`,
      [vehicleId]
    );
    if (vehicleRows.length === 0 || !vehicleRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active vehicle not found' };
    }
    const vehicle = vehicleRows[0];

    // 2. Idempotency check under the vehicle lock.
    if (trimmedKey) {
      const [existingKeys] = await conn.query(
        `SELECT new_values
           FROM audit_logs
          WHERE entity_name = 'intake_idempotency'
            AND entity_id = ?
          LIMIT 1`,
        [trimmedKey]
      );
      if (existingKeys.length > 0) {
        const parsedVal =
          typeof existingKeys[0].new_values === 'string'
            ? JSON.parse(existingKeys[0].new_values)
            : existingKeys[0].new_values;
        const existingOrder = await fetchAdvisorOrderRow(
          conn,
          Number(parsedVal.serviceOrderId)
        );
        await conn.rollback();
        if (existingOrder) {
          return {
            statusCode: 200,
            data: toAdvisorOrderDto(existingOrder),
          };
        }
      }
    }

    // 3. Validate customer exists & is active, and owns the locked vehicle.
    const [customerRows] = await conn.query(
      `SELECT customer_id, is_active
         FROM customers
        WHERE customer_id = ?
        LIMIT 1`,
      [customerId]
    );
    if (customerRows.length === 0 || !customerRows[0].is_active) {
      await conn.rollback();
      return { statusCode: 404, error: 'Active customer not found' };
    }
    if (Number(vehicle.customer_id) !== customerId) {
      await conn.rollback();
      return {
        statusCode: 409,
        error: 'Selected vehicle does not belong to the selected customer',
      };
    }

    // 4. Validate mileage inside the same transaction (must not regress).
    const currentOdometer = Number(vehicle.current_odometer_km || 0);
    if (odometerInKm < currentOdometer) {
      await conn.rollback();
      return {
        statusCode: 400,
        error: `Odometer (${odometerInKm} km) cannot be less than current recorded mileage (${currentOdometer} km)`,
      };
    }

    // 5. Insert PENDING service order with estimate_approved = NULL (never auto-approved).
    const [insertRes] = await conn.query(
      `INSERT INTO service_orders
        (appointment_id, vehicle_id, customer_id, advisor_id, odometer_in_km,
         reported_problem, inspection_findings, status, estimated_cost,
         estimate_approved, estimate_decided_at, estimated_completion, is_archived)
       VALUES (NULL, ?, ?, ?, ?, ?, ?, 'PENDING', 0.00, NULL, NULL, ?, 0)`,
      [
        vehicleId,
        customerId,
        user.employeeId,
        odometerInKm,
        reportedProblem,
        inspectionFindings,
        etaParsed.mysqlUtc,
      ]
    );
    const serviceOrderId = Number(insertRes.insertId);

    // 6. Write initial immutable status_history row (NULL -> PENDING).
    await conn.query(
      `INSERT INTO status_history
        (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, NULL, 'PENDING', ?, 'Walk-in vehicle check-in')`,
      [serviceOrderId, user.userId]
    );

    // 7. Record intake mileage and update vehicle odometer if increased.
    await conn.query(
      `INSERT INTO vehicle_mileage_history
        (vehicle_id, odometer_km, source, service_order_id, recorded_by, notes)
       VALUES (?, ?, 'SERVICE_INTAKE', ?, ?, 'Recorded during service intake')`,
      [vehicleId, odometerInKm, serviceOrderId, user.userId]
    );
    if (odometerInKm > currentOdometer) {
      await conn.query(
        'UPDATE vehicles SET current_odometer_km = ? WHERE vehicle_id = ?',
        [odometerInKm, vehicleId]
      );
    }

    // 8. Persist idempotency key in the same transaction.
    if (trimmedKey) {
      await conn.query(
        `INSERT INTO audit_logs
          (user_id, action, entity_name, entity_id, new_values)
         VALUES (?, 'INTAKE_IDEMPOTENCY', 'intake_idempotency', ?, ?)`,
        [user.userId, trimmedKey, JSON.stringify({ serviceOrderId })]
      );
    }

    const createdRow = await fetchAdvisorOrderRow(conn, serviceOrderId);
    await conn.commit();

    return {
      statusCode: 201,
      data: toAdvisorOrderDto(createdRow),
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * FR-16: Update or clear estimated_completion (SERVICE_ADVISOR / ADMIN only).
 * Store UTC and notify the owner only when the saved pickup time changes.
 */
async function updateEstimatedCompletion(serviceOrderId, estimatedCompletionRaw) {
  const etaParsed = parseUtcDatetimeInput(estimatedCompletionRaw);
  if (!etaParsed.ok) {
    return { statusCode: 400, error: etaParsed.error };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [[existing]] = await conn.query(
      'SELECT customer_id,status,estimated_completion FROM service_orders WHERE service_order_id=? FOR UPDATE',
      [serviceOrderId]
    );
    if (!existing) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    if (existing.status === 'DELIVERED' || existing.status === 'CANCELLED') {
      await conn.rollback();
      return {
        statusCode: 409,
        error: `Cannot update pickup estimate for a ${existing.status} order`,
      };
    }

    await conn.query(
      'UPDATE service_orders SET estimated_completion = ? WHERE service_order_id = ?',
      [etaParsed.mysqlUtc, serviceOrderId]
    );

    const updated = await fetchAdvisorOrderRow(conn, serviceOrderId);
    if (toIsoOrNull(existing.estimated_completion) !== toIsoOrNull(updated.estimated_completion)) {
      // The order lock filters concurrent retries. A later change back to the
      // same time is a distinct event and must not be suppressed.
      await createNotificationOnce(conn, {
        customerId: existing.customer_id,
        serviceOrderId,
        notificationType: 'ESTIMATED_DATE_CHANGED',
        message: 'Your estimated pickup time has changed. Check your service details.',
        dedupKey: 'pickup:' + serviceOrderId + ':' + randomUUID(),
      });
    }
    await conn.commit();
    return {
      statusCode: 200,
      data: toAdvisorOrderDto(updated),
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

module.exports = {
  parseUtcDatetimeInput,
  isLatestEstimateApproved,
  getCustomerHome,
  getOrderByIdForUser,
  getTechnicianAssignedOrders,
  startAssignedOrder,
  getAdvisorIntakeOptions,
  getAdvisorOrders,
  getActiveTechnicians,
  assignTechnicianToOrder,
  createPendingServiceOrder,
  updateEstimatedCompletion,
};
