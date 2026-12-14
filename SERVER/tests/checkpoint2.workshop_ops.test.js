const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const pool = require('../src/db/pool');
const { createApp } = require('../src/app');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestCP2_LocalOnly_#2026';

let server;
let baseUrl;
let adminToken;
let advisorToken;
let techToken;
let cust1Token;
let cust2Token;

let advisorEmpId;
let techEmpId;
let cust1Id;
let veh1Id;
let partId;
let svcIntervalId;

let orderPendingId;
let orderInServiceId;
let orderWaitingId;
let orderDeliveredId;
let orderOverdueId;
let orderCompletedForReminderId;

async function req(method, path, { token, body } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

async function login(username, password = TEST_PW) {
  const r = await req('POST', '/api/v1/auth/login', {
    body: { username, password },
  });
  assert.equal(r.status, 200, `Login failed for ${username}`);
  return r.data.token;
}

async function cleanupFixture() {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [users] = await conn.query(
      "SELECT user_id FROM users WHERE username LIKE 'test_cp2_%'"
    );
    const userIds = users.map((u) => Number(u.user_id));

    if (userIds.length > 0) {
      const [custs] = await conn.query(
        'SELECT customer_id FROM customers WHERE user_id IN (?)',
        [userIds]
      );
      const custIds = custs.map((c) => Number(c.customer_id));
      if (custIds.length > 0) {
        const [notifs] = await conn.query(
          'SELECT notification_id FROM notifications WHERE customer_id IN (?)',
          [custIds]
        );
        const notifIds = notifs.map((n) => Number(n.notification_id));
        if (notifIds.length > 0) {
          await conn.query(
            'DELETE FROM notification_dedup_keys WHERE notification_id IN (?)',
            [notifIds]
          );
          await conn.query('DELETE FROM notifications WHERE notification_id IN (?)', [
            notifIds,
          ]);
        }

        const [orders] = await conn.query(
          'SELECT service_order_id FROM service_orders WHERE customer_id IN (?)',
          [custIds]
        );
        const orderIds = orders.map((o) => Number(o.service_order_id));
        if (orderIds.length > 0) {
          await conn.query('DELETE FROM part_usage WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM service_order_items WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM status_history WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM service_orders WHERE service_order_id IN (?)', [orderIds]);
        }
        await conn.query('DELETE FROM vehicles WHERE customer_id IN (?)', [custIds]);
        await conn.query('DELETE FROM customers WHERE customer_id IN (?)', [custIds]);
      }
      await conn.query('DELETE FROM audit_logs WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }

    await conn.query("DELETE FROM spare_parts WHERE part_number LIKE 'TEST-CP2-%'");
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_CP2_%'");
    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

before(async () => {
  await cleanupFixture();

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const pwHash = hashPassword(TEST_PW);

    const addUser = async (username, role) => {
      const [u] = await conn.query(
        'INSERT INTO users (username, email, password_hash, role, is_active) VALUES (?, ?, ?, ?, 1)',
        [username, `${username}@test.local`, pwHash, role]
      );
      return Number(u.insertId);
    };

    const admUid = await addUser('test_cp2_admin', 'ADMIN');
    const advUid = await addUser('test_cp2_adv', 'SERVICE_ADVISOR');
    const techUid = await addUser('test_cp2_tech', 'TECHNICIAN');
    const c1Uid = await addUser('test_cp2_cust1', 'CUSTOMER');
    const c2Uid = await addUser('test_cp2_cust2', 'CUSTOMER');

    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'CP2 Admin', 'ADMIN', 'test_cp2_admin@test.local', 1)",
      [admUid]
    );
    const [ae] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'CP2 Adv', 'SERVICE_ADVISOR', 'test_cp2_adv@test.local', 1)",
      [advUid]
    );
    advisorEmpId = Number(ae.insertId);
    const [te] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'CP2 Tech', 'TECHNICIAN', 'test_cp2_tech@test.local', 1)",
      [techUid]
    );
    techEmpId = Number(te.insertId);

    const [c1] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'CP2 Owner 1', '01970000001', 'test_cp2_cust1@test.local', 1)",
      [c1Uid]
    );
    cust1Id = Number(c1.insertId);
    await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'CP2 Owner 2', '01970000002', 'test_cp2_cust2@test.local', 1)",
      [c2Uid]
    );

    // Vehicle odometer 30000 km (will be due for 5000 km interval after 20000 km service)
    const [v1] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TCP2 100', 'Toyota', 'Corolla', 2022, 30000, 1)",
      [cust1Id]
    );
    veh1Id = Number(v1.insertId);

    const [sp] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-CP2-PAD', 'CP2 Low Stock Pad', 300.00, 1, 3, 1)"
    );
    partId = Number(sp.insertId);

    const [st] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, interval_km, interval_days, is_active) VALUES ('TEST_CP2_OIL', 'Oil interval service', 400.00, 5000, 90, 1)"
    );
    svcIntervalId = Number(st.insertId);

    const mkOrder = async (status, estCompletionSql = 'NULL', odometer = 25000, completedSql = 'NULL') => {
      const [o] = await conn.query(
        `INSERT INTO service_orders
           (vehicle_id, customer_id, advisor_id, odometer_in_km, reported_problem,
            status, estimated_cost, estimated_completion, completed_at)
         VALUES (?, ?, ?, ?, 'CP2 test order', ?, 500.00, ${estCompletionSql}, ${completedSql})`,
        [veh1Id, cust1Id, advisorEmpId, odometer, status]
      );
      return Number(o.insertId);
    };

    orderPendingId = await mkOrder('PENDING');
    orderInServiceId = await mkOrder('IN_SERVICE');
    orderWaitingId = await mkOrder('WAITING_FOR_PARTS');
    orderDeliveredId = await mkOrder('DELIVERED');
    orderOverdueId = await mkOrder('IN_SERVICE', "DATE_SUB(UTC_TIMESTAMP(), INTERVAL 3 HOUR)");

    // Completed order 120 days ago at 20,000 km -> due by BOTH days (90d) and km (20000+5000 <= 30000)
    orderCompletedForReminderId = await mkOrder(
      'COMPLETED',
      'NULL',
      20000,
      'DATE_SUB(UTC_TIMESTAMP(), INTERVAL 120 DAY)'
    );
    await conn.query(
      "INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status) VALUES (?, ?, 1.00, 400.00, 'DONE')",
      [orderCompletedForReminderId, svcIntervalId]
    );

    // Add 1 USED part and 1 unissued REQUESTED part on orderInServiceId to test inventory safety on cancel
    await conn.query(
      "INSERT INTO part_usage (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status) VALUES (?, ?, ?, 1, 1, 300.00, 'USED')",
      [orderInServiceId, partId, techEmpId]
    );
    await conn.query(
      "INSERT INTO part_usage (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status) VALUES (?, ?, ?, 2, 0, 300.00, 'REQUESTED')",
      [orderInServiceId, partId, techEmpId]
    );

    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }

  const app = createApp();
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;

  adminToken = await login('test_cp2_admin');
  advisorToken = await login('test_cp2_adv');
  techToken = await login('test_cp2_tech');
  cust1Token = await login('test_cp2_cust1');
  cust2Token = await login('test_cp2_cust2');
});

after(async () => {
  if (server) {
    await new Promise((resolve) => server.close(resolve));
  }
  await cleanupFixture();
  await pool.end();
});

describe('Checkpoint 2: Workshop Operations (FR-11, FR-12, FR-16, FR-17, FR-18)', () => {
  it('FR-11: enforces allowed & denied cancellations, terminal state guards, part_usage safety, and stock integrity', async () => {
    // Non-advisor forbidden
    const techCancel = await req('POST', `/api/v1/service-orders/${orderPendingId}/cancel`, {
      token: techToken,
      body: { reason: 'Not allowed' },
    });
    assert.equal(techCancel.status, 403);

    // Blank reason rejected
    const blankReason = await req('POST', `/api/v1/service-orders/${orderPendingId}/cancel`, {
      token: advisorToken,
      body: { reason: '   ' },
    });
    assert.equal(blankReason.status, 400);

    // Terminal DELIVERED rejected
    const termCancel = await req('POST', `/api/v1/service-orders/${orderDeliveredId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Cannot cancel delivered' },
    });
    assert.equal(termCancel.status, 409);
    assert.equal(termCancel.data.code, 'INVALID_CANCELLATION_STATUS');

    // PENDING -> CANCELLED succeeds
    const cPend = await req('POST', `/api/v1/service-orders/${orderPendingId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Customer declined quote' },
    });
    assert.equal(cPend.status, 200);
    assert.equal(cPend.data.status, 'CANCELLED');

    // Re-cancelling already CANCELLED -> 409
    const reCancel = await req('POST', `/api/v1/service-orders/${orderPendingId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Second cancel' },
    });
    assert.equal(reCancel.status, 409);

    // IN_SERVICE without customer approval -> 409 CUSTOMER_APPROVAL_REQUIRED
    const inSvcNoApp = await req('POST', `/api/v1/service-orders/${orderInServiceId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Stop work' },
    });
    assert.equal(inSvcNoApp.status, 409);
    assert.equal(inSvcNoApp.data.code, 'CUSTOMER_APPROVAL_REQUIRED');

    // IN_SERVICE WITH customer approval -> succeeds, cancels unissued part, preserves USED part & stock
    const inSvcOk = await req('POST', `/api/v1/service-orders/${orderInServiceId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Customer approved stopping work', customerApprovedCancellation: true },
    });
    assert.equal(inSvcOk.status, 200);
    assert.equal(inSvcOk.data.cancelledPartRequests, 1);
    assert.equal(inSvcOk.data.preservedUsedParts, 1);

    const [[stockAfter]] = await pool.query(
      'SELECT quantity_in_stock FROM spare_parts WHERE part_id = ?',
      [partId]
    );
    assert.equal(Number(stockAfter.quantity_in_stock), 1, 'Stock must not be silently mutated');

    // WAITING_FOR_PARTS without customerRefusedDelay -> 409 CUSTOMER_REFUSAL_REQUIRED
    const waitNoRef = await req('POST', `/api/v1/service-orders/${orderWaitingId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Parts delay' },
    });
    assert.equal(waitNoRef.status, 409);
    assert.equal(waitNoRef.data.code, 'CUSTOMER_REFUSAL_REQUIRED');

    const waitOk = await req('POST', `/api/v1/service-orders/${orderWaitingId}/cancel`, {
      token: advisorToken,
      body: { reason: 'Customer refused parts wait', customerRefusedDelay: true },
    });
    assert.equal(waitOk.status, 200);
  });

  it('FR-16 & FR-17: enforces ADMIN-only RBAC (403 for non-admin), overdue UTC detection, low-stock parts, and catalog/employee management', async () => {
    for (const tok of [advisorToken, techToken, cust1Token]) {
      const r = await req('GET', '/api/v1/admin/overview', { token: tok });
      assert.equal(r.status, 403);
    }

    const overview = await req('GET', '/api/v1/admin/overview', { token: adminToken });
    assert.equal(overview.status, 200);
    assert.ok(
      overview.data.overdueOrders.some((o) => o.serviceOrderId === orderOverdueId),
      'Overdue active order must appear in overdueOrders'
    );
    assert.ok(
      overview.data.lowStockParts.some((p) => p.partId === partId),
      'Low stock part (1 <= 3) must appear in lowStockParts'
    );

    // Create service type with exact decimal string + interval rules
    const stRes = await req('POST', '/api/v1/admin/service-types', {
      token: adminToken,
      body: {
        name: 'TEST_CP2_BRAKE_CHECK',
        standardPrice: '275.50',
        intervalKm: 10000,
        intervalDays: 180,
      },
    });
    assert.equal(stRes.status, 201);
    assert.equal(stRes.data.serviceType.standardPrice, '275.50');
    assert.equal(stRes.data.serviceType.intervalKm, 10000);

    // Create spare part with reorder level
    const partRes = await req('POST', '/api/v1/admin/parts', {
      token: adminToken,
      body: {
        partNumber: 'TEST-CP2-FLT',
        name: 'CP2 Oil Filter',
        unitPrice: '185.00',
        quantityInStock: 4,
        reorderLevel: 2,
      },
    });
    assert.equal(partRes.status, 201);
    assert.equal(partRes.data.part.unitPrice, '185.00');

    // Create employee
    const empRes = await req('POST', '/api/v1/admin/employees', {
      token: adminToken,
      body: {
        username: 'test_cp2_newtech',
        password: 'SyntheticFixtureOnly1!',
        fullName: 'CP2 New Tech',
        role: 'TECHNICIAN',
        email: 'test_cp2_newtech@test.local',
      },
    });
    assert.equal(empRes.status, 201);
    assert.equal(empRes.data.employee.role, 'TECHNICIAN');
  });

  it('FR-18 & FR-12: evaluates due maintenance reminders, deduplicates notifications on repeat runs, and enforces owner-only notification privacy', async () => {
    const eval1 = await req('POST', '/api/v1/admin/reminders/evaluate', {
      token: adminToken,
      body: { vehicleId: veh1Id },
    });
    assert.equal(eval1.status, 200);
    assert.equal(eval1.data.dueCount, 1);
    assert.equal(eval1.data.reminders[0].dueByKm, true);
    assert.equal(eval1.data.reminders[0].dueByDate, true);
    assert.equal(eval1.data.reminders[0].notificationCreated, true);

    // Repeat evaluation MUST deduplicate (notificationCreated === false, zero duplicate alerts)
    const eval2 = await req('POST', '/api/v1/admin/reminders/evaluate', {
      token: adminToken,
      body: { vehicleId: veh1Id },
    });
    assert.equal(eval2.status, 200);
    assert.equal(eval2.data.reminders[0].notificationCreated, false);

    // Owner sees their notifications (cancellation + reminder)
    const notifs1 = await req('GET', '/api/v1/customer/notifications', {
      token: cust1Token,
    });
    assert.equal(notifs1.status, 200);
    const reminderNotifs = notifs1.data.notifications.filter(
      (n) => n.notificationType === 'SERVICE_REMINDER'
    );
    assert.equal(reminderNotifs.length, 1, 'Deduplicated to strictly 1 reminder notification');

    // Cross-customer cannot see or mark cust1's notification read (403)
    const notifs2 = await req('GET', '/api/v1/customer/notifications', {
      token: cust2Token,
    });
    assert.equal(notifs2.status, 200);
    assert.equal(notifs2.data.notifications.length, 0);

    const crossRead = await req(
      'PATCH',
      `/api/v1/customer/notifications/${reminderNotifs[0].notificationId}/read`,
      { token: cust2Token }
    );
    assert.equal(crossRead.status, 403);

    // Owner marks own notification read -> 200
    const ownerRead = await req(
      'PATCH',
      `/api/v1/customer/notifications/${reminderNotifs[0].notificationId}/read`,
      { token: cust1Token }
    );
    assert.equal(ownerRead.status, 200);
    assert.equal(ownerRead.data.isRead, true);
  });
});
