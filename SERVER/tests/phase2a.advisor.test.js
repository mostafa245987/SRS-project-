const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP2APass!2026';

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
    await conn.query(
      "DELETE FROM audit_logs WHERE entity_name = 'intake_idempotency' AND entity_id LIKE 'test-p2a-%'"
    );
    const [uRows] = await conn.query(
      "SELECT user_id FROM users WHERE username LIKE 'test_p2a_%'"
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
          await conn.query('DELETE FROM status_history WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM vehicle_mileage_history WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM notifications WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM service_orders WHERE service_order_id IN (?)', [orderIds]);
        }
        await conn.query('DELETE FROM vehicles WHERE customer_id IN (?)', [custIds]);
        await conn.query('DELETE FROM customers WHERE customer_id IN (?)', [custIds]);
      }
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }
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

    const advUid = await insertUser('test_p2a_adv', 'SERVICE_ADVISOR');
    const techUid = await insertUser('test_p2a_tech', 'TECHNICIAN');
    const cust1Uid = await insertUser('test_p2a_cust1', 'CUSTOMER');
    const cust2Uid = await insertUser('test_p2a_cust2', 'CUSTOMER');

    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2A Advisor', 'SERVICE_ADVISOR', 'test_p2a_adv@test.local', 1)",
      [advUid]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2A Tech', 'TECHNICIAN', 'test_p2a_tech@test.local', 1)",
      [techUid]
    );

    const [c1] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P2A Customer 1', '01800000001', 'test_p2a_cust1@test.local', 1)",
      [cust1Uid]
    );
    const [c2] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P2A Customer 2', '01800000002', 'test_p2a_cust2@test.local', 1)",
      [cust2Uid]
    );

    const [v1] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP2 2026', 'Kia', 'Cerato', 2023, 10000, 1)",
      [c1.insertId]
    );
    const [v2] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP2 9999', 'Mazda', '3', 2022, 22000, 1)",
      [c2.insertId]
    );

    fx = {
      cust1Id: Number(c1.insertId),
      cust2Id: Number(c2.insertId),
      veh1Id: Number(v1.insertId),
      veh2Id: Number(v2.insertId),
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

test('failed intake (mileage regression, owner mismatch, naive ETA) leaves zero partial records', async () => {
  const { token } = await loginAs('test_p2a_adv');

  // 1. Mileage regression (9000 < 10000) -> 400
  const lowMile = await fetch(`${baseUrl}/api/v1/service-orders`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      'Idempotency-Key': 'test-p2a-fail-mile',
    },
    body: JSON.stringify({
      customerId: fx.cust1Id,
      vehicleId: fx.veh1Id,
      odometerInKm: 9000,
      reportedProblem: 'Noise from front suspension',
    }),
  });
  assert.equal(lowMile.status, 400);

  // 2. Owner mismatch (cust1 + veh2) -> 409
  const mismatch = await fetch(`${baseUrl}/api/v1/service-orders`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      'Idempotency-Key': 'test-p2a-fail-owner',
    },
    body: JSON.stringify({
      customerId: fx.cust1Id,
      vehicleId: fx.veh2Id,
      odometerInKm: 22500,
      reportedProblem: 'Oil change',
    }),
  });
  assert.equal(mismatch.status, 409);

  // 3. Naive timestamp without timezone offset -> 400
  const naiveEta = await fetch(`${baseUrl}/api/v1/service-orders`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
      'Idempotency-Key': 'test-p2a-fail-tz',
    },
    body: JSON.stringify({
      customerId: fx.cust1Id,
      vehicleId: fx.veh1Id,
      odometerInKm: 10200,
      reportedProblem: 'Wheel alignment',
      estimatedCompletion: '2026-12-12T23:45:00',
    }),
  });
  assert.equal(naiveEta.status, 400);

  // Verify ZERO partial records were left behind across all tables.
  const [orders] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM service_orders WHERE customer_id = ?',
    [fx.cust1Id]
  );
  const [mileage] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM vehicle_mileage_history WHERE vehicle_id = ?',
    [fx.veh1Id]
  );
  const [audits] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM audit_logs WHERE entity_name = 'intake_idempotency' AND entity_id LIKE 'test-p2a-fail-%'"
  );
  const [veh] = await pool.query(
    'SELECT current_odometer_km FROM vehicles WHERE vehicle_id = ?',
    [fx.veh1Id]
  );

  assert.equal(Number(orders[0].cnt), 0);
  assert.equal(Number(mileage[0].cnt), 0);
  assert.equal(Number(audits[0].cnt), 0);
  assert.equal(Number(veh[0].current_odometer_km), 10000);
});

test('advisor creates walk-in PENDING order (unapproved), concurrent double-submit with same Idempotency-Key creates only 1 order, and near-midnight UTC round-trips cleanly', async () => {
  const { token } = await loginAs('test_p2a_adv');

  // Near-midnight in Africa/Cairo (UTC+02:00): 2026-12-13 00:15+02:00 === 2026-12-12T22:15:00.000Z
  const payload = {
    customerId: fx.cust1Id,
    vehicleId: fx.veh1Id,
    odometerInKm: 10350,
    reportedProblem: 'Brake squeal at low speed',
    inspectionFindings: 'INTERNAL_P2A_FINDING_DO_NOT_LEAK',
    estimatedCompletion: '2026-12-13T00:15:00+02:00',
  };

  // Fire two concurrent submissions with the exact same Idempotency-Key.
  const [res1, res2] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        'Idempotency-Key': 'test-p2a-double-submit-1',
      },
      body: JSON.stringify(payload),
    }),
    fetch(`${baseUrl}/api/v1/service-orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        'Idempotency-Key': 'test-p2a-double-submit-1',
      },
      body: JSON.stringify(payload),
    }),
  ]);

  const statuses = [res1.status, res2.status].sort();
  assert.deepEqual(statuses, [200, 201]);

  const body1 = await res1.json();
  const body2 = await res2.json();
  assert.equal(body1.serviceOrderId, body2.serviceOrderId);
  assert.equal(body1.status, 'PENDING');
  assert.equal(body1.estimateApproved, null);
  assert.equal(body1.estimatedCompletion, '2026-12-12T22:15:00.000Z');
  fx.createdOrderId = body1.serviceOrderId;

  // Verify DB has exactly 1 order, 1 status_history, 1 vehicle_mileage_history, updated odometer, 0 notifications.
  const [orders] = await pool.query(
    'SELECT status, estimate_approved, appointment_id FROM service_orders WHERE customer_id = ?',
    [fx.cust1Id]
  );
  assert.equal(orders.length, 1);
  assert.equal(orders[0].status, 'PENDING');
  assert.equal(orders[0].estimate_approved, null);
  assert.equal(orders[0].appointment_id, null);

  const [hist] = await pool.query(
    'SELECT old_status, new_status FROM status_history WHERE service_order_id = ?',
    [fx.createdOrderId]
  );
  assert.equal(hist.length, 1);
  assert.equal(hist[0].old_status, null);
  assert.equal(hist[0].new_status, 'PENDING');

  const [mileage] = await pool.query(
    'SELECT odometer_km, source FROM vehicle_mileage_history WHERE service_order_id = ?',
    [fx.createdOrderId]
  );
  assert.equal(mileage.length, 1);
  assert.equal(Number(mileage[0].odometer_km), 10350);
  assert.equal(mileage[0].source, 'SERVICE_INTAKE');

  const [veh] = await pool.query(
    'SELECT current_odometer_km FROM vehicles WHERE vehicle_id = ?',
    [fx.veh1Id]
  );
  assert.equal(Number(veh[0].current_odometer_km), 10350);

  // Verify customer sees exact new order ID + UTC near-midnight ETA and zero internal findings.
  const custLogin = await loginAs('test_p2a_cust1');
  const homeRes = await fetch(`${baseUrl}/api/v1/customer/home`, {
    headers: { Authorization: `Bearer ${custLogin.token}` },
  });
  assert.equal(homeRes.status, 200);
  const rawHome = await homeRes.text();
  assert.ok(!rawHome.includes('INTERNAL_P2A_FINDING'));
  const home = JSON.parse(rawHome);
  assert.equal(home.activeOrder.serviceOrderId, fx.createdOrderId);
  assert.equal(home.activeOrder.orderNumber, body1.orderNumber);
  assert.equal(home.activeOrder.status, 'PENDING');
  assert.equal(home.activeOrder.estimatedCompletion, '2026-12-12T22:15:00.000Z');
  assert.equal(home.vehicle.currentOdometerKm, 10350);
});

test('technician and customer are denied intake and ETA writes (FR-04, FR-16)', async () => {
  const techLogin = await loginAs('test_p2a_tech');
  const custLogin = await loginAs('test_p2a_cust1');

  for (const token of [techLogin.token, custLogin.token]) {
    const createRes = await fetch(`${baseUrl}/api/v1/service-orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        customerId: fx.cust1Id,
        vehicleId: fx.veh1Id,
        odometerInKm: 10400,
        reportedProblem: 'Unauthorized intake',
      }),
    });
    assert.equal(createRes.status, 403);

    const etaRes = await fetch(
      `${baseUrl}/api/v1/service-orders/${fx.createdOrderId}/estimated-completion`,
      {
        method: 'PATCH',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          estimatedCompletion: '2026-12-13T10:00:00Z',
        }),
      }
    );
    assert.equal(etaRes.status, 403);
  }
});

test('advisor can update and clear estimatedCompletion (UTC -> null)', async () => {
  const { token } = await loginAs('test_p2a_adv');

  const setRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.createdOrderId}/estimated-completion`,
    {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        estimatedCompletion: '2026-12-12T23:50:00+02:00',
      }),
    }
  );
  assert.equal(setRes.status, 200);
  const setBody = await setRes.json();
  assert.equal(setBody.estimatedCompletion, '2026-12-12T21:50:00.000Z');

  const clearRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.createdOrderId}/estimated-completion`,
    {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ estimatedCompletion: null }),
    }
  );
  assert.equal(clearRes.status, 200);
  const clearBody = await clearRes.json();
  assert.equal(clearBody.estimatedCompletion, null);
});

