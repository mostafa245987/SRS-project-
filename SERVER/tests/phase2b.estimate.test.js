const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP2BPass!2026';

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
      "SELECT user_id FROM users WHERE username LIKE 'test_p2b_%'"
    );
    const userIds = uRows.map((r) => Number(r.user_id));
    if (userIds.length > 0) {
      await conn.query('DELETE FROM audit_logs WHERE user_id IN (?)', [userIds]);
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
          await conn.query('DELETE FROM service_order_items WHERE service_order_id IN (?)', [orderIds]);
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
    await conn.query(
      "DELETE FROM service_types WHERE name IN ('Test P2B Oil Service', 'Test P2B Brake Service')"
    );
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

    const advUid = await insertUser('test_p2b_adv', 'SERVICE_ADVISOR');
    const techUid = await insertUser('test_p2b_tech', 'TECHNICIAN');
    const cust1Uid = await insertUser('test_p2b_cust1', 'CUSTOMER');
    const cust2Uid = await insertUser('test_p2b_cust2', 'CUSTOMER');

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2B Advisor', 'SERVICE_ADVISOR', 'test_p2b_adv@test.local', 1)",
      [advUid]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2B Tech', 'TECHNICIAN', 'test_p2b_tech@test.local', 1)",
      [techUid]
    );

    const [c1] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P2B Customer 1', '01700000001', 'test_p2b_cust1@test.local', 1)",
      [cust1Uid]
    );
    const [c2] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P2B Customer 2', '01700000002', 'test_p2b_cust2@test.local', 1)",
      [cust2Uid]
    );

    const [v1] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP2B 101', 'Toyota', 'Corolla', 2022, 30000, 1)",
      [c1.insertId]
    );

    const [st1] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('Test P2B Oil Service', 'Oil', 1200.00, 1)"
    );
    const [st2] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('Test P2B Brake Service', 'Brakes', 1800.00, 1)"
    );

    // Order A: PENDING with seeded ETA for main estimate/approval/concurrency tests.
    const [orderPending] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         inspection_findings, diagnostic_notes, status, estimated_cost, estimate_approved,
         estimated_completion, is_archived)
       VALUES (?, ?, ?, '2026-12-12 09:00:00', 30000, 'Brakes & oil',
         'INTERNAL_P2B_FINDING', 'INTERNAL_P2B_DIAG', 'PENDING', 0.00, NULL,
         '2026-12-12 16:30:00', 0)`,
      [v1.insertId, c1.insertId, advEmp.insertId]
    );

    // Order B: PENDING dedicated to advisor-vs-customer race test.
    const [orderRace] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         status, estimated_cost, estimate_approved, estimated_completion, is_archived)
       VALUES (?, ?, ?, '2026-12-12 09:30:00', 30000, 'Race order',
         'PENDING', 0.00, NULL, NULL, 0)`,
      [v1.insertId, c1.insertId, advEmp.insertId]
    );

    // Order C: IN_SERVICE (non-PENDING) to verify ownership-before-status 403 and 409 for owner.
    const [orderInService] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km, reported_problem,
         status, estimated_cost, estimate_approved, estimated_completion, is_archived)
       VALUES (?, ?, ?, '2026-12-12 08:00:00', 30000, 'Active order',
         'IN_SERVICE', 0.00, 1, NULL, 0)`,
      [v1.insertId, c1.insertId, advEmp.insertId]
    );

    fx = {
      orderId: Number(orderPending.insertId),
      raceOrderId: Number(orderRace.insertId),
      inServiceOrderId: Number(orderInService.insertId),
      st1Id: Number(st1.insertId),
      st2Id: Number(st2.insertId),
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

test('advisor publishes itemized estimate with exact BigInt decimal math, rejects floats & DECIMAL(12,2) overflow, preserves ETA & PENDING status', async () => {
  const { token } = await loginAs('test_p2b_adv');

  // Reject JS float number (must be exact decimal string)
  const floatRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [{ lineType: 'PART', description: 'Filter', quantity: '1', unitPrice: 150.5 }],
    }),
  });
  assert.equal(floatRes.status, 400);

  // Reject DECIMAL(12,2) overflow (> 9999999999.99)
  const overflowRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [
        { lineType: 'PART', description: 'Overflow part', quantity: '10', unitPrice: '2000000000.00' },
      ],
    }),
  });
  assert.equal(overflowRes.status, 400);

  // Publish v1: 1.50 * 333.33 = 500.00 (deterministic round-half-up) + 1 * 500.00 = 1000.00 EGP
  const pubRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      expectedVersionHash: null,
      customerNotes: 'Includes OEM oil filter.',
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1.50', unitPrice: '333.33' },
        { lineType: 'PART', description: 'OEM Oil Filter', quantity: '1', unitPrice: '500.00' },
      ],
    }),
  });
  assert.equal(pubRes.status, 200);
  const { estimate: v1 } = await pubRes.json();
  assert.equal(v1.versionNumber, 1);
  assert.equal(v1.currency, 'EGP');
  assert.equal(v1.servicesSubtotal, '500.00');
  assert.equal(v1.partsSubtotal, '500.00');
  assert.equal(v1.total, '1000.00');
  assert.equal(v1.customerNotes, 'Includes OEM oil filter.');
  assert.equal(v1.currentDecision, null);
  fx.v1 = v1;

  // Verify DB order stays PENDING, ETA unchanged, estimated_cost synced, service_order_items synced
  const [ord] = await pool.query(
    'SELECT status, estimated_cost, estimate_approved, estimated_completion FROM service_orders WHERE service_order_id = ?',
    [fx.orderId]
  );
  assert.equal(ord[0].status, 'PENDING');
  assert.equal(String(ord[0].estimated_cost), '1000.00');
  assert.equal(ord[0].estimate_approved, null);
  assert.equal(new Date(ord[0].estimated_completion).toISOString(), '2026-12-12T16:30:00.000Z');
});

test('owning customer approves v1, ETA edit does not reset approval, and customer DTO leaks zero internal notes', async () => {
  const cust = await loginAs('test_p2b_cust1');
  const adv = await loginAs('test_p2b_adv');

  const detailsRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/details`, {
    headers: { Authorization: `Bearer ${cust.token}` },
  });
  assert.equal(detailsRes.status, 200);
  const rawDetails = await detailsRes.text();
  assert.ok(!rawDetails.includes('INTERNAL_P2B_'));

  const approveRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: fx.v1.versionNumber,
        versionHash: fx.v1.versionHash,
        decision: 'APPROVED',
      }),
    }
  );
  assert.equal(approveRes.status, 200);
  const { estimate: approvedEst } = await approveRes.json();
  assert.equal(approvedEst.currentDecision.decision, 'APPROVED');

  // Updating pickup ETA must NOT reset estimate_approved or bump estimate version!
  const etaRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimated-completion`,
    {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ estimatedCompletion: '2026-12-12T18:00:00Z' }),
    }
  );
  assert.equal(etaRes.status, 200);

  const [ord] = await pool.query(
    'SELECT status, estimate_approved FROM service_orders WHERE service_order_id = ?',
    [fx.orderId]
  );
  assert.equal(ord[0].status, 'PENDING');
  assert.equal(Number(ord[0].estimate_approved), 1);
});

test('same-total edit with different line items bumps version, changes hash, resets approval, preserves v1 snapshot, and rejects stale v1 decision with 409', async () => {
  const adv = await loginAs('test_p2b_adv');
  const cust = await loginAs('test_p2b_cust1');

  // Same 1000.00 EGP total, different line items!
  const revRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: fx.v1.versionNumber,
      expectedVersionHash: fx.v1.versionHash,
      customerNotes: 'Switched to brake inspection bundle.',
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st2Id, quantity: '1', unitPrice: '700.00' },
        { lineType: 'PART', description: 'Brake Cleaner Spray', quantity: '1', unitPrice: '300.00' },
      ],
    }),
  });
  assert.equal(revRes.status, 200);
  const { estimate: v2 } = await revRes.json();
  assert.equal(v2.versionNumber, 2);
  assert.equal(v2.total, '1000.00');
  assert.notEqual(v2.versionHash, fx.v1.versionHash);
  assert.equal(v2.currentDecision, null);
  assert.equal(v2.decisionHistory.length, 1); // Prior v1 APPROVED decision preserved!
  fx.v2 = v2;

  // Stale customer decision against v1 must return 409 STALE_ESTIMATE.
  const staleRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: fx.v1.versionNumber,
        versionHash: fx.v1.versionHash,
        decision: 'DECLINED',
      }),
    }
  );
  assert.equal(staleRes.status, 409);
  const staleBody = await staleRes.json();
  assert.equal(staleBody.code, 'STALE_ESTIMATE');

  // Customer reloads v2 and declines v2.
  const decV2Res = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: fx.v2.versionNumber,
        versionHash: fx.v2.versionHash,
        decision: 'DECLINED',
        decisionNote: 'Will defer brake service.',
      }),
    }
  );
  assert.equal(decV2Res.status, 200);
  const { estimate: afterDecline } = await decV2Res.json();
  assert.equal(afterDecline.currentDecision.decision, 'DECLINED');
  assert.equal(afterDecline.decisionHistory.length, 2); // Both v1 APPROVED and v2 DECLINED preserved!

  const [ord] = await pool.query(
    'SELECT status, estimate_approved FROM service_orders WHERE service_order_id = ?',
    [fx.orderId]
  );
  assert.equal(ord[0].status, 'PENDING');
  assert.equal(Number(ord[0].estimate_approved), 0);
});

test('concurrent advisor saves serialize under FOR UPDATE lock: one succeeds (200), stale one gets 409', async () => {
  const adv = await loginAs('test_p2b_adv');

  const reqA = fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: fx.v2.versionNumber,
      expectedVersionHash: fx.v2.versionHash,
      items: [{ lineType: 'PART', description: 'Concurrent A', quantity: '1', unitPrice: '400.00' }],
    }),
  });
  const reqB = fetch(`${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: fx.v2.versionNumber,
      expectedVersionHash: fx.v2.versionHash,
      items: [{ lineType: 'PART', description: 'Concurrent B', quantity: '1', unitPrice: '450.00' }],
    }),
  });

  const [resA, resB] = await Promise.all([reqA, reqB]);
  const statuses = [resA.status, resB.status].sort();
  assert.deepEqual(statuses, [200, 409]);
});

test('advisor save racing customer decision under order lock serializes cleanly', async () => {
  const adv = await loginAs('test_p2b_adv');
  const cust = await loginAs('test_p2b_cust1');

  // Publish v1 on raceOrderId
  const v1Res = await fetch(`${baseUrl}/api/v1/service-orders/${fx.raceOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [{ lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '1200.00' }],
    }),
  });
  assert.equal(v1Res.status, 200);
  const { estimate: raceV1 } = await v1Res.json();

  // Race: advisor revises v1 -> v2 while customer tries to approve v1
  const raceItemId = raceV1.items[0].serviceOrderItemId;
  assert.ok(Number.isInteger(raceItemId) && raceItemId > 0);
  const [advRes, custRes] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceOrderId}/estimate`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        expectedVersionNumber: raceV1.versionNumber,
        expectedVersionHash: raceV1.versionHash,
        items: [
          {
            lineType: 'SERVICE',
            serviceTypeId: fx.st1Id,
            serviceOrderItemId: raceItemId,
            quantity: '1',
            unitPrice: '1300.00',
          },
        ],
      }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceOrderId}/estimate/decision`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: raceV1.versionNumber,
        versionHash: raceV1.versionHash,
        decision: 'APPROVED',
      }),
    }),
  ]);

  // Advisor always succeeds (200). Customer either won lock first (200, then advisor reset current approval to NULL while preserving v1 decision) OR lost lock (409 STALE_ESTIMATE).
  assert.equal(advRes.status, 200);
  assert.ok(custRes.status === 200 || custRes.status === 409);

  // Final DB state MUST have version 2 active with estimate_approved = NULL (never approved v2!).
  const [ord] = await pool.query(
    'SELECT estimate_approved FROM service_orders WHERE service_order_id = ?',
    [fx.raceOrderId]
  );
  assert.equal(ord[0].estimate_approved, null);
});

test('strict RBAC and ownership-before-status enforcement (403 for non-owner, technician, and advisor decision override)', async () => {
  const adv = await loginAs('test_p2b_adv');
  const tech = await loginAs('test_p2b_tech');
  const cust2 = await loginAs('test_p2b_cust2');

  // Non-owning customer gets 403 even on a non-PENDING (IN_SERVICE) order (never 409!)
  const cust2Details = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.inServiceOrderId}/details`,
    { headers: { Authorization: `Bearer ${cust2.token}` } }
  );
  assert.equal(cust2Details.status, 403);

  const cust2Decide = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.inServiceOrderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${cust2.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: 1,
        versionHash: 'a'.repeat(64),
        decision: 'APPROVED',
      }),
    }
  );
  assert.equal(cust2Decide.status, 403);

  // Technician gets 403 on all estimate endpoints
  const techDetails = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/details`,
    { headers: { Authorization: `Bearer ${tech.token}` } }
  );
  assert.equal(techDetails.status, 403);

  const techPut = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate`,
    {
      method: 'PUT',
      headers: { Authorization: `Bearer ${tech.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        expectedVersionNumber: 0,
        items: [{ lineType: 'PART', description: 'X', quantity: '1', unitPrice: '10.00' }],
      }),
    }
  );
  assert.equal(techPut.status, 403);

  const techDecide = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${tech.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: 1,
        versionHash: 'a'.repeat(64),
        decision: 'APPROVED',
      }),
    }
  );
  assert.equal(techDecide.status, 403);

  // Service Advisor gets 403 on customer decision endpoint (no advisor override in Phase 2B)
  const advDecide = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.orderId}/estimate/decision`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        versionNumber: 1,
        versionHash: 'a'.repeat(64),
        decision: 'APPROVED',
      }),
    }
  );
  assert.equal(advDecide.status, 403);
});

test('Pre-2C regression: safe service_order_items reconciliation preserves worked items, rejects removal/duplicates/missing IDs without mutating state', async () => {
  const adv = await loginAs('test_p2b_adv');
  const cust1 = await loginAs('test_p2b_cust1');

  const [ordRes] = await pool.query(
    `INSERT INTO service_orders
      (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
       reported_problem, status, estimated_cost, estimate_approved, is_archived)
     SELECT vehicle_id, customer_id, advisor_id, '2026-12-12 11:00:00', 20000,
            'Reconciliation regression check', 'PENDING', 0.00, NULL, 0
       FROM service_orders WHERE service_order_id = ?`,
    [fx.orderId]
  );
  const recOrderId = Number(ordRes.insertId);

  // 1. Reject duplicate catalogue serviceTypeId (400 DUPLICATE_SERVICE_LINE)
  const dupRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '500.00' },
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '600.00' },
      ],
    }),
  });
  assert.equal(dupRes.status, 400);
  assert.equal((await dupRes.json()).code, 'DUPLICATE_SERVICE_LINE');

  // 2. Publish initial v1 with st1Id
  const v1Res = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '500.00' },
      ],
    }),
  });
  assert.equal(v1Res.status, 200);
  const { estimate: v1 } = await v1Res.json();
  const itemId1 = v1.items[0].serviceOrderItemId;
  assert.ok(Number.isInteger(itemId1) && itemId1 > 0);

  // Customer approves v1
  const appRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${cust1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      versionNumber: v1.versionNumber,
      versionHash: v1.versionHash,
      decision: 'APPROVED',
    }),
  });
  assert.equal(appRes.status, 200);

  // Simulate recorded technician work on itemId1
  await pool.query(
    `UPDATE service_order_items
        SET work_status = 'IN_PROGRESS', labor_minutes = 45, work_notes = 'Drained oil'
      WHERE item_id = ?`,
    [itemId1]
  );

  // 3. Option A strict: omitting serviceOrderItemId for existing st1Id -> 409 MISSING_SERVICE_LINE_ID
  const missIdRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '550.00' },
      ],
    }),
  });
  assert.equal(missIdRes.status, 409);
  assert.equal((await missIdRes.json()).code, 'MISSING_SERVICE_LINE_ID');

  // 4. Attempting to remove worked itemId1 -> 409 WORKED_ITEM_PROTECTED; leaves items, revision & approval untouched
  const delWorkedRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st2Id, quantity: '1', unitPrice: '700.00' },
      ],
    }),
  });
  assert.equal(delWorkedRes.status, 409);
  assert.equal((await delWorkedRes.json()).code, 'WORKED_ITEM_PROTECTED');

  // Verify zero mutation after rejected edits
  const [ordAfterReject] = await pool.query(
    'SELECT estimate_approved FROM service_orders WHERE service_order_id = ?',
    [recOrderId]
  );
  assert.equal(Number(ordAfterReject[0].estimate_approved), 1);
  const [revCountAfterReject] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM estimate_revisions WHERE service_order_id = ?',
    [recOrderId]
  );
  assert.equal(Number(revCountAfterReject[0].cnt), 1);

  // Helper to assert zero partial writes after a rejected edit
  const snapshotOrderState = async () => {
    const [o] = await pool.query(
      'SELECT estimated_cost, estimate_approved, estimate_decided_at FROM service_orders WHERE service_order_id = ?',
      [recOrderId]
    );
    const [items] = await pool.query(
      'SELECT item_id, service_type_id, quantity, price_charged, labor_minutes, work_notes, work_status FROM service_order_items WHERE service_order_id = ? ORDER BY item_id',
      [recOrderId]
    );
    const [revs] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM estimate_revisions WHERE service_order_id = ?',
      [recOrderId]
    );
    const [audits] = await pool.query(
      "SELECT COUNT(*) AS cnt FROM audit_logs WHERE entity_name = 'estimate_revisions'"
    );
    return {
      estimatedCost: String(o[0].estimated_cost),
      estimateApproved: o[0].estimate_approved,
      estimateDecidedAt: o[0].estimate_decided_at ? new Date(o[0].estimate_decided_at).toISOString() : null,
      items,
      revCount: Number(revs[0].cnt),
      auditCount: Number(audits[0].cnt),
    };
  };

  const stateBeforeRejects = await snapshotOrderState();

  // 4b. Changing QUANTITY on worked itemId1 (even alongside adding st2Id) -> 409 WORKED_ITEM_PROTECTED, zero partial writes
  const qtyWorkedRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: itemId1,
          quantity: '2',
          unitPrice: '500.00',
        },
        { lineType: 'SERVICE', serviceTypeId: fx.st2Id, quantity: '1', unitPrice: '700.00' },
      ],
    }),
  });
  assert.equal(qtyWorkedRes.status, 409);
  assert.equal((await qtyWorkedRes.json()).code, 'WORKED_ITEM_PROTECTED');
  assert.deepEqual(await snapshotOrderState(), stateBeforeRejects);

  // 4c. Changing UNIT PRICE on worked itemId1 (even alongside adding st2Id) -> 409 WORKED_ITEM_PROTECTED, zero partial writes
  const priceWorkedRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: itemId1,
          quantity: '1',
          unitPrice: '550.00',
        },
        { lineType: 'SERVICE', serviceTypeId: fx.st2Id, quantity: '1', unitPrice: '700.00' },
      ],
    }),
  });
  assert.equal(priceWorkedRes.status, 409);
  assert.equal((await priceWorkedRes.json()).code, 'WORKED_ITEM_PROTECTED');
  assert.deepEqual(await snapshotOrderState(), stateBeforeRejects);

  // 5. Valid revision keeping worked itemId1 IDENTICAL (type, qty, unitPrice) + adding st2Id preserves work fields!
  const v2Res = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      customerNotes: 'Added brake inspection alongside existing oil work.',
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: itemId1,
          quantity: '1',
          unitPrice: '500.00',
        },
        { lineType: 'SERVICE', serviceTypeId: fx.st2Id, quantity: '1', unitPrice: '700.00' },
      ],
    }),
  });
  assert.equal(v2Res.status, 200);
  const { estimate: v2 } = await v2Res.json();
  assert.equal(v2.versionNumber, 2);
  assert.equal(v2.currentDecision, null);

  const [itemRows] = await pool.query(
    'SELECT item_id, service_type_id, quantity, price_charged, labor_minutes, work_notes, work_status FROM service_order_items WHERE item_id = ?',
    [itemId1]
  );
  assert.equal(itemRows.length, 1);
  assert.equal(Number(itemRows[0].item_id), itemId1);
  assert.equal(String(itemRows[0].quantity), '1.00');
  assert.equal(String(itemRows[0].price_charged), '500.00');
  assert.equal(Number(itemRows[0].labor_minutes), 45);
  assert.equal(itemRows[0].work_notes, 'Drained oil');
  assert.equal(itemRows[0].work_status, 'IN_PROGRESS');

  // 6. Legacy snapshot safeguard: strip serviceOrderItemId from v2 snapshot & verify advisor GET /details hydrates it
  //    while DB items_snapshot remains byte-for-byte unchanged.
  const stripped = v2.items.map(({ serviceOrderItemId, ...rest }) => rest);
  const strippedJson = JSON.stringify(stripped);
  await pool.query(
    'UPDATE estimate_revisions SET items_snapshot = ? WHERE revision_id = ?',
    [strippedJson, v2.revisionId]
  );
  const [rawBefore] = await pool.query(
    'SELECT CAST(items_snapshot AS CHAR) AS snap FROM estimate_revisions WHERE revision_id = ?',
    [v2.revisionId]
  );
  const hydratedRes = await fetch(`${baseUrl}/api/v1/service-orders/${recOrderId}/details`, {
    headers: { Authorization: `Bearer ${adv.token}` },
  });
  assert.equal(hydratedRes.status, 200);
  const hydratedBody = await hydratedRes.json();
  assert.equal(hydratedBody.estimate.editable, true);
  assert.equal(hydratedBody.estimate.items[0].serviceOrderItemId, itemId1);
  const [rawAfter] = await pool.query(
    'SELECT CAST(items_snapshot AS CHAR) AS snap FROM estimate_revisions WHERE revision_id = ?',
    [v2.revisionId]
  );
  assert.equal(rawAfter[0].snap, rawBefore[0].snap);
});

test('Phase 2C follow-up: customer DTO sanitization omits serviceOrderItemId and item_id across all customer endpoints', async () => {
  const adv = await loginAs('test_p2b_adv');
  const cust1 = await loginAs('test_p2b_cust1');

  const [ordRes] = await pool.query(
    `INSERT INTO service_orders
      (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
       reported_problem, status, estimated_cost, estimate_approved, is_archived)
     SELECT vehicle_id, customer_id, advisor_id, '2026-12-12 12:00:00', 20100,
            'Customer DTO sanitization check', 'PENDING', 0.00, NULL, 0
       FROM service_orders WHERE service_order_id = ?`,
    [fx.orderId]
  );
  const sanOrderId = Number(ordRes.insertId);

  const pubRes = await fetch(`${baseUrl}/api/v1/service-orders/${sanOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      items: [{ lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '600.00' }],
    }),
  });
  assert.equal(pubRes.status, 200);
  const { estimate: v1 } = await pubRes.json();
  assert.ok(Number.isInteger(v1.items[0].serviceOrderItemId)); // Advisor gets it

  // 1. GET /details as CUSTOMER -> zero internal item keys
  const detRes = await fetch(`${baseUrl}/api/v1/service-orders/${sanOrderId}/details`, {
    headers: { Authorization: `Bearer ${cust1.token}` },
  });
  assert.equal(detRes.status, 200);
  const detBody = await detRes.json();
  for (const item of detBody.estimate.items) {
    assert.equal('serviceOrderItemId' in item, false);
    assert.equal('item_id' in item, false);
  }

  // 2. POST /estimate/decision as CUSTOMER -> zero internal item keys
  const decRes = await fetch(`${baseUrl}/api/v1/service-orders/${sanOrderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${cust1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      versionNumber: v1.versionNumber,
      versionHash: v1.versionHash,
      decision: 'APPROVED',
    }),
  });
  assert.equal(decRes.status, 200);
  const decBody = await decRes.json();
  for (const item of decBody.estimate.items) {
    assert.equal('serviceOrderItemId' in item, false);
    assert.equal('item_id' in item, false);
  }

  // 3. GET /customer/home & GET /service-orders/:id as CUSTOMER -> zero internal item keys
  const homeRaw = await (
    await fetch(`${baseUrl}/api/v1/customer/home`, {
      headers: { Authorization: `Bearer ${cust1.token}` },
    })
  ).text();
  assert.ok(!homeRaw.includes('serviceOrderItemId'));
  assert.ok(!homeRaw.includes('item_id'));

  const byIdRaw = await (
    await fetch(`${baseUrl}/api/v1/service-orders/${sanOrderId}`, {
      headers: { Authorization: `Bearer ${cust1.token}` },
    })
  ).text();
  assert.ok(!byIdRaw.includes('serviceOrderItemId'));
  assert.ok(!byIdRaw.includes('item_id'));
});

test('Phase 2C follow-up: legacy resolution safeguards (pre-seeded claimedItemIds, no partial hydration, non-PENDING read-only, missing/ambiguous block, lock-time drift A & B, customer still reads)', async () => {
  const adv = await loginAs('test_p2b_adv');
  const cust1 = await loginAs('test_p2b_cust1');

  const createIsolatedOrder = async (status = 'PENDING') => {
    const [r] = await pool.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
         reported_problem, status, estimated_cost, estimate_approved, is_archived)
       SELECT vehicle_id, customer_id, advisor_id, '2026-12-12 12:30:00', 20200,
              'Legacy resolution safeguard check', ?, 0.00, NULL, 0
         FROM service_orders WHERE service_order_id = ?`,
      [status, fx.orderId]
    );
    return Number(r.insertId);
  };

  // --- Case 1: Non-PENDING order with legacy snapshot does NOT hydrate & keeps items_snapshot untouched ---
  const nonPendId = await createIsolatedOrder('IN_SERVICE');
  const [npItem] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [nonPendId, fx.st1Id]
  );
  const legacyOneLine = [
    {
      lineType: 'SERVICE',
      serviceTypeId: fx.st1Id,
      description: 'Legacy Oil',
      quantity: '1.00',
      unitPriceCents: 50000,
      unitPrice: '500.00',
      lineTotalCents: 50000,
      lineTotal: '500.00',
    },
  ];
  await pool.query(
    `INSERT INTO estimate_revisions
      (service_order_id, version_number, version_hash, currency,
       services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
     VALUES (?, 1, ?, 'EGP', 50000, 0, 50000, ?, (SELECT user_id FROM users WHERE username = 'test_p2b_adv'))`,
    [nonPendId, 'b'.repeat(64), JSON.stringify(legacyOneLine)]
  );
  const npDet = await (
    await fetch(`${baseUrl}/api/v1/service-orders/${nonPendId}/details`, {
      headers: { Authorization: `Bearer ${adv.token}` },
    })
  ).json();
  assert.equal(npDet.estimate.editable, false);
  assert.equal('serviceOrderItemId' in npDet.estimate.items[0], false);
  assert.ok(npItem.insertId > 0);

  // --- Case 2: Safeguards 1 & 2 (pre-seed claimedItemIds + NO partial hydration) + Customer still reads ---
  const preSeedOrderId = await createIsolatedOrder('PENDING');
  const [psItem1] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [preSeedOrderId, fx.st1Id]
  );
  const [psItem2] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 700.00, 'PLANNED')`,
    [preSeedOrderId, fx.st2Id]
  );
  // Snapshot has: line 1 (legacy st2Id -> would match psItem2), line 2 (modern st1Id claiming psItem1),
  // line 3 (legacy st1Id -> CANNOT claim already-claimed psItem1 -> fails!)
  const mixedSnap = [
    {
      lineType: 'SERVICE',
      serviceTypeId: fx.st2Id,
      description: 'Legacy st2',
      quantity: '1.00',
      unitPriceCents: 70000,
      unitPrice: '700.00',
      lineTotalCents: 70000,
      lineTotal: '700.00',
    },
    {
      lineType: 'SERVICE',
      serviceTypeId: fx.st1Id,
      serviceOrderItemId: Number(psItem1.insertId),
      description: 'Modern st1',
      quantity: '1.00',
      unitPriceCents: 50000,
      unitPrice: '500.00',
      lineTotalCents: 50000,
      lineTotal: '500.00',
    },
    {
      lineType: 'SERVICE',
      serviceTypeId: fx.st1Id,
      description: 'Legacy st1 colliding with claimed',
      quantity: '1.00',
      unitPriceCents: 50000,
      unitPrice: '500.00',
      lineTotalCents: 50000,
      lineTotal: '500.00',
    },
  ];
  await pool.query(
    `INSERT INTO estimate_revisions
      (service_order_id, version_number, version_hash, currency,
       services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
     VALUES (?, 1, ?, 'EGP', 170000, 0, 170000, ?, (SELECT user_id FROM users WHERE username = 'test_p2b_adv'))`,
    [preSeedOrderId, 'c'.repeat(64), JSON.stringify(mixedSnap)]
  );
  const psAdvDet = await (
    await fetch(`${baseUrl}/api/v1/service-orders/${preSeedOrderId}/details`, {
      headers: { Authorization: `Bearer ${adv.token}` },
    })
  ).json();
  assert.equal(psAdvDet.estimate.editable, false);
  assert.equal(psAdvDet.estimate.editBlockedCode, 'LEGACY_ITEM_RESOLUTION_BLOCKED');
  // Safeguard 2: line 0 (st2Id) must NOT be partially hydrated with psItem2!
  assert.equal(psAdvDet.estimate.items[0].serviceOrderItemId, undefined);
  assert.ok(psItem2.insertId > 0);

  // Customer MUST still read 200 OK with zero internal IDs
  const psCustRes = await fetch(`${baseUrl}/api/v1/service-orders/${preSeedOrderId}/details`, {
    headers: { Authorization: `Bearer ${cust1.token}` },
  });
  assert.equal(psCustRes.status, 200);
  const psCustBody = await psCustRes.json();
  assert.equal(psCustBody.estimate.items.length, 3);
  for (const item of psCustBody.estimate.items) {
    assert.equal('serviceOrderItemId' in item, false);
  }

  // --- Case 3: Safeguard 3a — Read succeeds (editable: true), then DB drifts to AMBIGUOUS before save ---
  const driftAOrderId = await createIsolatedOrder('PENDING');
  const [daItem1] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [driftAOrderId, fx.st1Id]
  );
  const driftAHash = 'd'.repeat(64);
  await pool.query(
    `INSERT INTO estimate_revisions
      (service_order_id, version_number, version_hash, currency,
       services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
     VALUES (?, 1, ?, 'EGP', 50000, 0, 50000, ?, (SELECT user_id FROM users WHERE username = 'test_p2b_adv'))`,
    [driftAOrderId, driftAHash, JSON.stringify(legacyOneLine)]
  );
  const daRead = await (
    await fetch(`${baseUrl}/api/v1/service-orders/${driftAOrderId}/details`, {
      headers: { Authorization: `Bearer ${adv.token}` },
    })
  ).json();
  assert.equal(daRead.estimate.editable, true);
  assert.equal(daRead.estimate.items[0].serviceOrderItemId, Number(daItem1.insertId));

  // Drift: duplicate identical row appears before save -> ambiguous!
  await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [driftAOrderId, fx.st1Id]
  );
  const daSaveRes = await fetch(`${baseUrl}/api/v1/service-orders/${driftAOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 1,
      expectedVersionHash: driftAHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: Number(daItem1.insertId),
          quantity: '1',
          unitPrice: '525.00',
        },
      ],
    }),
  });
  assert.equal(daSaveRes.status, 409);
  assert.equal((await daSaveRes.json()).code, 'LEGACY_ITEM_RESOLUTION_BLOCKED');
  const [daRevs] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM estimate_revisions WHERE service_order_id = ?',
    [driftAOrderId]
  );
  assert.equal(Number(daRevs[0].cnt), 1);

  // Customer STILL reads 200 OK even while ambiguous!
  const daCustRes = await fetch(`${baseUrl}/api/v1/service-orders/${driftAOrderId}/details`, {
    headers: { Authorization: `Bearer ${cust1.token}` },
  });
  assert.equal(daCustRes.status, 200);

  // --- Case 4: Safeguard 3b — Original row still exists, but a DIFFERENT row becomes the only exact match before save ---
  const driftBOrderId = await createIsolatedOrder('PENDING');
  const [dbItemA] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [driftBOrderId, fx.st1Id]
  );
  const driftBHash = 'e'.repeat(64);
  await pool.query(
    `INSERT INTO estimate_revisions
      (service_order_id, version_number, version_hash, currency,
       services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
     VALUES (?, 1, ?, 'EGP', 50000, 0, 50000, ?, (SELECT user_id FROM users WHERE username = 'test_p2b_adv'))`,
    [driftBOrderId, driftBHash, JSON.stringify(legacyOneLine)]
  );
  const dbRead = await (
    await fetch(`${baseUrl}/api/v1/service-orders/${driftBOrderId}/details`, {
      headers: { Authorization: `Bearer ${adv.token}` },
    })
  ).json();
  assert.equal(dbRead.estimate.editable, true);
  assert.equal(dbRead.estimate.items[0].serviceOrderItemId, Number(dbItemA.insertId));

  // Drift: original row dbItemA is altered (price 999.00) AND new row dbItemB (price 500.00) becomes the only exact match!
  await pool.query(
    'UPDATE service_order_items SET price_charged = 999.00 WHERE item_id = ?',
    [dbItemA.insertId]
  );
  const [dbItemB] = await pool.query(
    `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
     VALUES (?, ?, 1.00, 500.00, 'PLANNED')`,
    [driftBOrderId, fx.st1Id]
  );
  assert.notEqual(Number(dbItemB.insertId), Number(dbItemA.insertId));

  // Advisor submits stale ID dbItemA -> MUST reject 409 LEGACY_ITEM_RESOLUTION_BLOCKED without silently remapping to dbItemB!
  const dbSaveRes = await fetch(`${baseUrl}/api/v1/service-orders/${driftBOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 1,
      expectedVersionHash: driftBHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: Number(dbItemA.insertId),
          quantity: '1',
          unitPrice: '525.00',
        },
      ],
    }),
  });
  assert.equal(dbSaveRes.status, 409);
  assert.equal((await dbSaveRes.json()).code, 'LEGACY_ITEM_RESOLUTION_BLOCKED');

  // Verify zero partial writes (dbItemA still 999.00, dbItemB still 500.00, still 1 revision)
  const [dbItemsAfter] = await pool.query(
    'SELECT item_id, price_charged FROM service_order_items WHERE service_order_id = ? ORDER BY item_id',
    [driftBOrderId]
  );
  assert.equal(String(dbItemsAfter[0].price_charged), '999.00');
  assert.equal(String(dbItemsAfter[1].price_charged), '500.00');
  const [dbRevsAfter] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM estimate_revisions WHERE service_order_id = ?',
    [driftBOrderId]
  );
  assert.equal(Number(dbRevsAfter[0].cnt), 1);
});

