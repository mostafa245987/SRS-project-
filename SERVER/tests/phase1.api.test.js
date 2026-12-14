const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP1Pass!2026';

let server;
let baseUrl;
let fx = {};

async function loginAs(username) {
  const res = await fetch(`${baseUrl}/api/v1/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username, password: TEST_PW }),
  });
  assert.equal(res.status, 200, `Login failed for ${username}`);
  return res.json();
}

async function cleanupFixture() {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [uRows] = await conn.query(
      "SELECT user_id FROM users WHERE username LIKE 'test_p1_%'"
    );
    const userIds = uRows.map((r) => Number(r.user_id));
    if (userIds.length > 0) {
      const [cRows] = await conn.query(
        'SELECT customer_id FROM customers WHERE user_id IN (?)',
        [userIds]
      );
      const custIds = cRows.map((r) => Number(r.customer_id));
      if (custIds.length > 0) {
        const [oRows] = await conn.query(
          'SELECT service_order_id FROM service_orders WHERE customer_id IN (?)',
          [custIds]
        );
        const orderIds = oRows.map((r) => Number(r.service_order_id));
        if (orderIds.length > 0) {
          await conn.query('DELETE FROM estimate_decisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM estimate_revisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM notifications WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM status_history WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM part_usage WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM work_logs WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM technician_assignments WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM vehicle_mileage_history WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM service_orders WHERE service_order_id IN (?)', [orderIds]);
        }
        await conn.query('DELETE FROM vehicles WHERE customer_id IN (?)', [custIds]);
        await conn.query('DELETE FROM customers WHERE customer_id IN (?)', [custIds]);
      }
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }
    await conn.query("DELETE FROM spare_parts WHERE part_number = 'TEST-P1-PAD'");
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

    const insertUser = async (username, role) => {
      const [r] = await conn.query(
        'INSERT INTO users (username, email, password_hash, role, is_active) VALUES (?, ?, ?, ?, 1)',
        [username, `${username}@test.local`, pwHash, role]
      );
      return Number(r.insertId);
    };

    const advUid = await insertUser('test_p1_adv', 'SERVICE_ADVISOR');
    const tech1Uid = await insertUser('test_p1_tech1', 'TECHNICIAN');
    const tech2Uid = await insertUser('test_p1_tech2', 'TECHNICIAN');
    const custAUid = await insertUser('test_p1_custA', 'CUSTOMER');
    const custBUid = await insertUser('test_p1_custB', 'CUSTOMER');
    const custCUid = await insertUser('test_p1_custC', 'CUSTOMER');

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P1 Adv', 'SERVICE_ADVISOR', 'test_p1_adv@test.local', 1)",
      [advUid]
    );
    const [t1Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P1 Tech1', 'TECHNICIAN', 'test_p1_tech1@test.local', 1)",
      [tech1Uid]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P1 Tech2', 'TECHNICIAN', 'test_p1_tech2@test.local', 1)",
      [tech2Uid]
    );

    const [cA] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P1 Cust A', '01900000001', 'test_p1_custA@test.local', 1)",
      [custAUid]
    );
    const [cB] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P1 Cust B', '01900000002', 'test_p1_custB@test.local', 1)",
      [custBUid]
    );
    const [cC] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P1 Cust C', '01900000003', 'test_p1_custC@test.local', 1)",
      [custCUid]
    );

    const [vA] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP1 1001', 'Toyota', 'Corolla', 2022, 40000, 1)",
      [cA.insertId]
    );
    const [vB] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP1 1002', 'Honda', 'Civic', 2021, 50000, 1)",
      [cB.insertId]
    );
    const [vC] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP1 1003', 'Hyundai', 'Elantra', 2020, 60000, 1)",
      [cC.insertId]
    );

    const [part] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P1-PAD', 'Front ceramic brake pad set', 1000.00, 0, 2, 1)"
    );

    const [o1] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         inspection_findings, diagnostic_notes, status, estimated_cost, estimate_approved,
         estimated_completion, is_archived)
       VALUES (?, ?, ?, '2026-12-12 09:00:00', 40000, 'P1 brake service',
         'INTERNAL_ADVISOR_P1', 'INTERNAL_DIAG_P1', 'PENDING', 1500.00, 1,
         '2026-12-12 14:30:00', 0)`,
      [vA.insertId, cA.insertId, advEmp.insertId]
    );
    const [o2] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         status, estimated_cost, estimate_approved, estimated_completion, is_archived)
       VALUES (?, ?, ?, '2026-12-12 08:00:00', 50000, 'P1 rotor check',
         'WAITING_FOR_PARTS', 1200.00, 1, NULL, 0)`,
      [vB.insertId, cB.insertId, advEmp.insertId]
    );
    const [o3] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         status, estimated_cost, estimate_approved, estimated_completion, cancellation_reason, is_archived)
       VALUES (?, ?, ?, '2026-12-11 10:00:00', 60000, 'P1 AC check',
         'CANCELLED', 900.00, 0, NULL, 'Customer declined estimate.', 0)`,
      [vC.insertId, cC.insertId, advEmp.insertId]
    );

    await conn.query(
      'INSERT INTO technician_assignments (service_order_id, technician_id, assigned_by) VALUES (?, ?, ?)',
      [o1.insertId, t1Emp.insertId, advEmp.insertId]
    );
    // Phase 2C approval gate requires an APPROVED decision bound to the latest estimate_revisions row.
    const [p1Rev] = await conn.query(
      `INSERT INTO estimate_revisions
        (service_order_id, version_number, version_hash, currency,
         services_subtotal_cents, parts_subtotal_cents, total_cents,
         customer_notes, items_snapshot, created_by)
       VALUES (?, 1, ?, 'EGP', 150000, 0, 150000, NULL, '[]', ?)`,
      [o1.insertId, '1'.repeat(64), advUid]
    );
    await conn.query(
      `INSERT INTO estimate_decisions
        (service_order_id, revision_id, version_number, decision, decided_by_user_id, decided_by_role)
       VALUES (?, ?, 1, 'APPROVED', ?, 'CUSTOMER')`,
      [o1.insertId, p1Rev.insertId, custAUid]
    );
    await conn.query(
      "INSERT INTO work_logs (service_order_id, technician_id, activity_description) VALUES (?, ?, 'INTERNAL_WORK_LOG_P1')",
      [o1.insertId, t1Emp.insertId]
    );
    await conn.query(
      "INSERT INTO part_usage (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status, notes) VALUES (?, ?, ?, 1, 0, 1000.00, 'UNAVAILABLE', 'INTERNAL_PART_NOTE_P1')",
      [o2.insertId, part.insertId, t1Emp.insertId]
    );

    fx = {
      order1Id: Number(o1.insertId),
      order2Id: Number(o2.insertId),
      order3Id: Number(o3.insertId),
    };

    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }

  const app = createApp();
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      baseUrl = `http://127.0.0.1:${addr.port}`;
      resolve();
    });
  });
});

after(async () => {
  if (server) {
    await new Promise((resolve) => server.close(resolve));
  }
  await cleanupFixture();
  await pool.end();
});

test('health endpoint reports connected MySQL dev DB', async () => {
  const res = await fetch(`${baseUrl}/api/v1/health`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.status, 'ok');
  assert.equal(body.db, 'connected');
});

test('unauthenticated requests and invalid passwords are rejected with 401', async () => {
  const noAuth = await fetch(`${baseUrl}/api/v1/customer/home`);
  assert.equal(noAuth.status, 401);

  const badLogin = await fetch(`${baseUrl}/api/v1/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'test_p1_custA', password: 'SyntheticFixtureOnly2!' }),
  });
  assert.equal(badLogin.status, 401);
});

test('unassigned technician (test_p1_tech2) is denied reading and starting isolated Order 1', async () => {
  const { token } = await loginAs('test_p1_tech2');

  const getRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.order1Id}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(getRes.status, 403);

  const patchRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.order1Id}/status`,
    {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }
  );
  assert.equal(patchRes.status, 403);
});

test('assigned technician is blocked from non-Phase-1 transitions on server', async () => {
  const { token } = await loginAs('test_p1_tech1');

  for (const disallowed of ['COMPLETED', 'WAITING_FOR_PARTS', 'CANCELLED', 'DELIVERED']) {
    const res = await fetch(
      `${baseUrl}/api/v1/service-orders/${fx.order1Id}/status`,
      {
        method: 'PATCH',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ newStatus: disallowed }),
      }
    );
    assert.equal(res.status, 400);
  }
});

test('assigned technician starts isolated Order 1 with one history row and one FR-12 owner notification', async () => {
  const { token } = await loginAs('test_p1_tech1');

  const res = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.order1Id}/status`,
    {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }
  );
  assert.equal(res.status, 200);
  const updated = await res.json();
  assert.equal(updated.status, 'IN_SERVICE');

  const [histRows] = await pool.query(
    'SELECT old_status, new_status FROM status_history WHERE service_order_id = ?',
    [fx.order1Id]
  );
  assert.equal(histRows.length, 1);
  assert.equal(histRows[0].old_status, 'PENDING');
  assert.equal(histRows[0].new_status, 'IN_SERVICE');

  const [notifRows] = await pool.query(
    `SELECT n.notification_type, n.customer_id = so.customer_id AS is_owner
       FROM notifications n JOIN service_orders so USING(service_order_id)
      WHERE n.service_order_id = ?`,
    [fx.order1Id]
  );
  assert.deepEqual(notifRows, [{ notification_type: 'STATUS_CHANGED', is_owner: 1 }]);
});

test('owning customer sees persisted IN_SERVICE + UTC ETA with zero internal fields leaked', async () => {
  const { token } = await loginAs('test_p1_custA');

  const res = await fetch(`${baseUrl}/api/v1/customer/home`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(res.status, 200);
  const rawText = await res.text();
  assert.ok(!rawText.includes('INTERNAL_'));

  const body = JSON.parse(rawText);
  assert.equal(body.activeOrder.serviceOrderId, fx.order1Id);
  assert.equal(body.activeOrder.status, 'IN_SERVICE');
  assert.equal(body.activeOrder.estimatedCompletion, '2026-12-12T14:30:00.000Z');
});

test('other customer is denied reading Order 1 and sees own Waiting for Parts with null ETA', async () => {
  const { token } = await loginAs('test_p1_custB');

  const denied = await fetch(`${baseUrl}/api/v1/service-orders/${fx.order1Id}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(denied.status, 403);

  const homeRes = await fetch(`${baseUrl}/api/v1/customer/home`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(homeRes.status, 200);
  const homeText = await homeRes.text();
  assert.ok(!homeText.includes('INTERNAL_PART_NOTE'));

  const home = JSON.parse(homeText);
  assert.equal(home.activeOrder.status, 'WAITING_FOR_PARTS');
  assert.equal(home.activeOrder.estimatedCompletion, null);
});

test('cancelled customer sees CANCELLED with null ETA', async () => {
  const { token } = await loginAs('test_p1_custC');

  const res = await fetch(`${baseUrl}/api/v1/customer/home`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(res.status, 200);
  const home = await res.json();
  assert.equal(home.activeOrder.status, 'CANCELLED');
  assert.equal(home.activeOrder.estimatedCompletion, null);
});
