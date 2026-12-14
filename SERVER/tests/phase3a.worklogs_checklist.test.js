const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP3APass!2026';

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
      "SELECT user_id FROM users WHERE username LIKE 'test_p3a_%'"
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
          await conn.query('DELETE FROM work_logs WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM estimate_decisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM estimate_revisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM service_order_items WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM notifications WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM status_history WHERE service_order_id IN (?)', [orderIds]);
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
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_P3A_%'");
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

    // Insert extra filler user rows so test_p3a_tech1 is GUARANTEED to have user_id !== employee_id!
    await insertUser('test_p3a_pad1', 'CUSTOMER');
    await insertUser('test_p3a_pad2', 'CUSTOMER');
    await insertUser('test_p3a_pad3', 'CUSTOMER');

    const advUid = await insertUser('test_p3a_adv', 'SERVICE_ADVISOR');
    const tech1Uid = await insertUser('test_p3a_tech1', 'TECHNICIAN');
    const tech2Uid = await insertUser('test_p3a_tech2', 'TECHNICIAN');
    const custUid = await insertUser('test_p3a_cust', 'CUSTOMER');

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3A Adv', 'SERVICE_ADVISOR', 'test_p3a_adv@test.local', 1)",
      [advUid]
    );
    const [t1Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3A Tech 1', 'TECHNICIAN', 'test_p3a_tech1@test.local', 1)",
      [tech1Uid]
    );
    const [t2Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3A Tech 2', 'TECHNICIAN', 'test_p3a_tech2@test.local', 1)",
      [tech2Uid]
    );

    assert.notEqual(
      tech1Uid,
      Number(t1Emp.insertId),
      'Test invariant: tech1 user_id must differ from employee_id'
    );

    const [cust] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P3A Customer', '01930000001', 'test_p3a_cust@test.local', 1)",
      [custUid]
    );
    const [veh] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP3A 301', 'Subaru', 'Impreza', 2023, 15000, 1)",
      [cust.insertId]
    );

    const [st1] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3A_OIL', 'Synthetic oil service', 777.00, 1)"
    );
    const [st2] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3A_BRAKE', 'Brake pad inspection', 888.00, 1)"
    );
    const [st3] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3A_CANCELLED_SVC', 'Cancelled scope line', 333.00, 1)"
    );

    const insertOrder = async (status, problem) => {
      const [r] = await conn.query(
        `INSERT INTO service_orders
          (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
           reported_problem, inspection_findings, diagnostic_notes, status,
           estimated_cost, estimate_approved, estimated_completion, is_archived)
         VALUES (?, ?, ?, '2026-12-12 13:00:00', 15000, ?, 'INTERNAL_P3A_FINDINGS',
           'INTERNAL_P3A_DIAG', ?, 1665.00, 1, '2026-12-14 16:30:00', 0)`,
        [veh.insertId, cust.insertId, advEmp.insertId, problem, status]
      );
      return Number(r.insertId);
    };

    // Order A starts as PENDING (approved + assigned) so we test PENDING->IN_SERVICE (changed_by=user_id) then work_logs (technician_id=employee_id)
    const orderA = await insertOrder('PENDING', 'P3A main checklist and work logs');
    const orderB = await insertOrder('IN_SERVICE', 'P3A cross-order target');
    const orderPending = await insertOrder('PENDING', 'P3A still pending');
    const orderWaiting = await insertOrder('WAITING_FOR_PARTS', 'P3A waiting parts');
    const orderCancelled = await insertOrder('CANCELLED', 'P3A cancelled');
    const orderLockAssign = await insertOrder('IN_SERVICE', 'P3A lock stale assignment');
    const orderLockStatus = await insertOrder('IN_SERVICE', 'P3A lock stale status');

    // Seed approved estimate on orderA so tech1 can start it via Phase 2C endpoint
    const [revA] = await conn.query(
      `INSERT INTO estimate_revisions
        (service_order_id, version_number, version_hash, currency,
         services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
       VALUES (?, 1, ?, 'EGP', 166500, 0, 166500, ?, ?)`,
      [
        orderA,
        'a'.repeat(64),
        JSON.stringify([
          {
            lineType: 'SERVICE',
            serviceTypeId: Number(st1.insertId),
            description: 'TEST_P3A_OIL',
            quantity: '1.00',
            unitPriceCents: 77700,
            unitPrice: '777.00',
            lineTotalCents: 77700,
            lineTotal: '777.00',
          },
          {
            lineType: 'SERVICE',
            serviceTypeId: Number(st2.insertId),
            description: 'TEST_P3A_BRAKE',
            quantity: '1.00',
            unitPriceCents: 88800,
            unitPrice: '888.00',
            lineTotalCents: 88800,
            lineTotal: '888.00',
          },
        ]),
        advUid,
      ]
    );
    await conn.query(
      `INSERT INTO estimate_decisions
        (service_order_id, revision_id, version_number, decision, decided_by_user_id, decided_by_role)
       VALUES (?, ?, 1, 'APPROVED', ?, 'CUSTOMER')`,
      [orderA, revA.insertId, custUid]
    );

    // Seed service_order_items on orderA (2 PLANNED + 1 already CANCELLED)
    const [itemA1] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 777.00, 'PLANNED')`,
      [orderA, st1.insertId]
    );
    const [itemA2] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 888.00, 'PLANNED')`,
      [orderA, st2.insertId]
    );
    const [itemACancelled] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 333.00, 'CANCELLED')`,
      [orderA, st3.insertId]
    );
    // Seed item on orderB (cross-order isolation) & orderLockStatus
    const [itemB1] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 777.00, 'PLANNED')`,
      [orderB, st1.insertId]
    );
    const [itemLockStatus] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 777.00, 'PLANNED')`,
      [orderLockStatus, st1.insertId]
    );

    // Assign tech1 to orderA, orderPending, orderWaiting, orderCancelled, orderLockAssign, orderLockStatus
    // Assign tech2 to orderB
    for (const oid of [orderA, orderPending, orderWaiting, orderCancelled, orderLockAssign, orderLockStatus]) {
      await conn.query(
        'INSERT INTO technician_assignments (service_order_id, technician_id, assigned_by) VALUES (?, ?, ?)',
        [oid, t1Emp.insertId, advEmp.insertId]
      );
    }
    await conn.query(
      'INSERT INTO technician_assignments (service_order_id, technician_id, assigned_by) VALUES (?, ?, ?)',
      [orderB, t2Emp.insertId, advEmp.insertId]
    );

    fx = {
      tech1UserId: tech1Uid,
      tech1EmpId: Number(t1Emp.insertId),
      orderA,
      orderB,
      orderPending,
      orderWaiting,
      orderCancelled,
      orderLockAssign,
      orderLockStatus,
      itemA1: Number(itemA1.insertId),
      itemA2: Number(itemA2.insertId),
      itemACancelled: Number(itemACancelled.insertId),
      itemB1: Number(itemB1.insertId),
      itemLockStatus: Number(itemLockStatus.insertId),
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
      baseUrl = `http://127.0.0.1:${server.address().port}`;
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

test('Distinct user_id !== employee_id: PENDING->IN_SERVICE writes status_history.changed_by=user_id, work_logs writes technician_id=employee_id', async () => {
  const t1 = await loginAs('test_p3a_tech1');

  // Start Order A via Phase 2C endpoint
  const startRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.orderA}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(startRes.status, 200);

  // Append order-level work log
  const logRes = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/work-logs`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      activityDescription: 'INTERNAL_WORK_LOG_A1: Inspected oil pan and drain bolt.',
      diagnosticResult: 'INTERNAL_DIAG_A1: Oil filter gasket worn.',
    }),
  });
  assert.equal(logRes.status, 201);

  const [histRows] = await pool.query(
    'SELECT changed_by FROM status_history WHERE service_order_id = ?',
    [fx.orderA]
  );
  assert.equal(histRows.length, 1);
  assert.equal(Number(histRows[0].changed_by), fx.tech1UserId);

  const [wlRows] = await pool.query(
    'SELECT technician_id FROM work_logs WHERE service_order_id = ?',
    [fx.orderA]
  );
  assert.equal(wlRows.length, 1);
  assert.equal(Number(wlRows[0].technician_id), fx.tech1EmpId);
  assert.notEqual(Number(histRows[0].changed_by), Number(wlRows[0].technician_id));
});

test('Strict forward-only checklist transitions, CANCELLED immutability, Object.hasOwn partial PATCH, deterministic ordering, and all-DONE side-effect invariants', async () => {
  const t1 = await loginAs('test_p3a_tech1');

  // 1. Reject skipped transition PLANNED -> DONE (409)
  const skipRes = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'DONE' }),
  });
  assert.equal(skipRes.status, 409);
  assert.equal((await skipRes.json()).code, 'INVALID_WORK_STATUS_TRANSITION');

  // 2. Reject workStatus: 'CANCELLED' and workStatus: null (400)
  for (const badStatus of ['CANCELLED', null]) {
    const badRes = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ workStatus: badStatus }),
    });
    assert.equal(badRes.status, 400);
    assert.equal((await badRes.json()).code, 'INVALID_WORK_STATUS');
  }

  // 3. Reject forbidden pricing/scope fields (400 FORBIDDEN_ITEM_FIELD)
  for (const forbiddenPayload of [
    { priceCharged: '100.00' },
    { quantity: '5' },
    { serviceTypeId: 1 },
  ]) {
    const fRes = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(forbiddenPayload),
    });
    assert.equal(fRes.status, 400);
    assert.equal((await fRes.json()).code, 'FORBIDDEN_ITEM_FIELD');
  }

  // 4. Reject ANY update (including notes-only or labor-only) to already CANCELLED item (409 CANCELLED_ITEM_IMMUTABLE)
  for (const cancelledAttempt of [
    { workNotes: 'Should fail on cancelled' },
    { laborMinutes: 15 },
    { workStatus: 'IN_PROGRESS' },
  ]) {
    const cRes = await fetch(
      `${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemACancelled}`,
      {
        method: 'PATCH',
        headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(cancelledAttempt),
      }
    );
    assert.equal(cRes.status, 409);
    assert.equal((await cRes.json()).code, 'CANCELLED_ITEM_IMMUTABLE');
  }

  // 5. Notes-only & labor-only PATCH preserves PLANNED status
  const notesOnly = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      laborMinutes: 35,
      workNotes: 'INTERNAL_ITEM_NOTE_A1: Prepared synthetic 5W-30.',
    }),
  });
  assert.equal(notesOnly.status, 200);
  const notesOnlyBody = await notesOnly.json();
  assert.equal(notesOnlyBody.item.workStatus, 'PLANNED');
  assert.equal(notesOnlyBody.item.laborMinutes, 35);
  assert.equal(notesOnlyBody.item.workNotes, 'INTERNAL_ITEM_NOTE_A1: Prepared synthetic 5W-30.');

  // 6. Status-only PATCH (PLANNED -> IN_PROGRESS) MUST preserve labor_minutes=35 and work_notes!
  const toInProg = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'IN_PROGRESS' }),
  });
  assert.equal(toInProg.status, 200);
  const inProgBody = await toInProg.json();
  assert.equal(inProgBody.item.workStatus, 'IN_PROGRESS');
  assert.equal(inProgBody.item.laborMinutes, 35);
  assert.equal(inProgBody.item.workNotes, 'INTERNAL_ITEM_NOTE_A1: Prepared synthetic 5W-30.');

  // 7. Reject backward transition IN_PROGRESS -> PLANNED (409)
  const back1 = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'PLANNED' }),
  });
  assert.equal(back1.status, 409);
  assert.equal((await back1.json()).code, 'INVALID_WORK_STATUS_TRANSITION');

  // 8. Advance IN_PROGRESS -> DONE, then reject backward DONE -> IN_PROGRESS and DONE -> PLANNED
  const toDone1 = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'DONE' }),
  });
  assert.equal(toDone1.status, 200);
  assert.equal((await toDone1.json()).item.workStatus, 'DONE');

  for (const backward of ['IN_PROGRESS', 'PLANNED']) {
    const bRes = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ workStatus: backward }),
    });
    assert.equal(bRes.status, 409);
    assert.equal((await bRes.json()).code, 'INVALID_WORK_STATUS_TRANSITION');
  }

  // Advance itemA2 PLANNED -> IN_PROGRESS -> DONE so ALL active checklist items are DONE
  await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA2}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'IN_PROGRESS', laborMinutes: 40 }),
  });
  const toDone2 = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA2}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'DONE' }),
  });
  assert.equal(toDone2.status, 200);

  // Add second work log to verify deterministic DESC ordering
  const log2Res = await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/work-logs`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ activityDescription: 'INTERNAL_WORK_LOG_A2: Road-tested brakes.' }),
  });
  assert.equal(log2Res.status, 201);

  // Verify GET /technician/orders/:id/work: deterministic ordering & ZERO pricing fields
  const workRaw = await (
    await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/work`, {
      headers: { Authorization: `Bearer ${t1.token}` },
    })
  ).text();
  assert.ok(!workRaw.includes('777.00'));
  assert.ok(!workRaw.includes('888.00'));
  assert.ok(!workRaw.includes('1665'));
  assert.ok(!workRaw.includes('priceCharged'));
  const workData = JSON.parse(workRaw);
  assert.deepEqual(
    workData.items.map((i) => i.itemId),
    [fx.itemA1, fx.itemA2, fx.itemACancelled]
  );
  assert.equal(workData.workLogs.length, 2);
  assert.ok(workData.workLogs[0].workLogId > workData.workLogs[1].workLogId);

  // Verify side-effect invariants: order stays IN_SERVICE, still 1 status_history row, estimate & ETA untouched
  const [ord] = await pool.query(
    'SELECT status, estimated_cost, estimate_approved, estimated_completion FROM service_orders WHERE service_order_id = ?',
    [fx.orderA]
  );
  assert.equal(ord[0].status, 'IN_SERVICE');
  assert.equal(String(ord[0].estimated_cost), '1665.00');
  assert.equal(Number(ord[0].estimate_approved), 1);
  assert.equal(new Date(ord[0].estimated_completion).toISOString(), '2026-12-14T16:30:00.000Z');
  const [histCount] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM status_history WHERE service_order_id = ?',
    [fx.orderA]
  );
  assert.equal(Number(histCount[0].cnt), 1);
});

test('RBAC, 403-before-404, non-IN_SERVICE 409, cross-order item isolation, and zero customer DTO leakage', async () => {
  const adv = await loginAs('test_p3a_adv');
  const t1 = await loginAs('test_p3a_tech1');
  const t2 = await loginAs('test_p3a_tech2');
  const cust = await loginAs('test_p3a_cust');

  // Non-technicians & unassigned technician get 403 (even on nonexistent order ID 9999999 -> 403-before-404!)
  for (const tok of [adv.token, cust.token, t2.token]) {
    assert.equal(
      (await fetch(`${baseUrl}/api/v1/technician/orders/9999999/work`, {
        headers: { Authorization: `Bearer ${tok}` },
      })).status,
      403
    );
    assert.equal(
      (await fetch(`${baseUrl}/api/v1/technician/orders/9999999/work-logs`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${tok}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ activityDescription: 'Should be 403' }),
      })).status,
      403
    );
    assert.equal(
      (await fetch(`${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemA1}`, {
        method: 'PATCH',
        headers: { Authorization: `Bearer ${tok}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ workNotes: 'Should be 403' }),
      })).status,
      403
    );
  }

  // Non-IN_SERVICE orders (PENDING, WAITING_FOR_PARTS, CANCELLED) -> 409 ORDER_NOT_IN_SERVICE
  for (const oid of [fx.orderPending, fx.orderWaiting, fx.orderCancelled]) {
    const r = await fetch(`${baseUrl}/api/v1/technician/orders/${oid}/work-logs`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ activityDescription: 'Not in service' }),
    });
    assert.equal(r.status, 409);
    assert.equal((await r.json()).code, 'ORDER_NOT_IN_SERVICE');
  }

  // Cross-order item guard: tech1 assigned to orderA tries to update itemB1 (belongs to orderB) -> 404, zero writes
  const crossRes = await fetch(
    `${baseUrl}/api/v1/technician/orders/${fx.orderA}/items/${fx.itemB1}`,
    {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ workNotes: 'CROSS_ORDER_ATTACK' }),
    }
  );
  assert.equal(crossRes.status, 404);
  const [bItem] = await pool.query(
    'SELECT work_notes FROM service_order_items WHERE item_id = ?',
    [fx.itemB1]
  );
  assert.equal(bItem[0].work_notes, null);

  // Customer DTO leakage check across ALL customer endpoints
  for (const url of [
    `${baseUrl}/api/v1/customer/home`,
    `${baseUrl}/api/v1/service-orders/${fx.orderA}`,
    `${baseUrl}/api/v1/service-orders/${fx.orderA}/details`,
  ]) {
    const res = await fetch(url, { headers: { Authorization: `Bearer ${cust.token}` } });
    assert.equal(res.status, 200);
    const raw = await res.text();
    for (const forbidden of [
      'INTERNAL_WORK_LOG',
      'INTERNAL_DIAG',
      'INTERNAL_ITEM_NOTE',
      'INTERNAL_P3A_',
      'laborMinutes',
      'workNotes',
      'serviceOrderItemId',
      'item_id',
    ]) {
      assert.ok(!raw.includes(forbidden), `Leaked '${forbidden}' in ${url}`);
    }
  }
});

test('In-transaction lock recheck: stale assignment (403) and stale status (409) under FOR UPDATE with zero partial writes', async () => {
  const t1 = await loginAs('test_p3a_tech1');

  // Test A: Stale assignment under FOR UPDATE (using GREATEST(assigned_at, CURRENT_TIMESTAMP))
  const lockConnA = await pool.getConnection();
  try {
    await lockConnA.beginTransaction();
    await lockConnA.query(
      'SELECT service_order_id FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [fx.orderLockAssign]
    );

    const waitingLogReq = fetch(
      `${baseUrl}/api/v1/technician/orders/${fx.orderLockAssign}/work-logs`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ activityDescription: 'Should fail after unassign' }),
      }
    );

    await new Promise((r) => setTimeout(r, 120));
    await lockConnA.query(
      `UPDATE technician_assignments
          SET unassigned_at = GREATEST(assigned_at, CURRENT_TIMESTAMP)
        WHERE service_order_id = ? AND unassigned_at IS NULL`,
      [fx.orderLockAssign]
    );
    await lockConnA.commit();

    const resA = await waitingLogReq;
    assert.equal(resA.status, 403);
    const [wlCount] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM work_logs WHERE service_order_id = ?',
      [fx.orderLockAssign]
    );
    assert.equal(Number(wlCount[0].cnt), 0);
  } finally {
    lockConnA.release();
  }

  // Test B: Stale status under FOR UPDATE (IN_SERVICE -> WAITING_FOR_PARTS)
  const lockConnB = await pool.getConnection();
  try {
    await lockConnB.beginTransaction();
    await lockConnB.query(
      'SELECT service_order_id FROM service_orders WHERE service_order_id = ? FOR UPDATE',
      [fx.orderLockStatus]
    );

    const waitingItemReq = fetch(
      `${baseUrl}/api/v1/technician/orders/${fx.orderLockStatus}/items/${fx.itemLockStatus}`,
      {
        method: 'PATCH',
        headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ workStatus: 'IN_PROGRESS', laborMinutes: 20 }),
      }
    );

    await new Promise((r) => setTimeout(r, 120));
    await lockConnB.query(
      "UPDATE service_orders SET status = 'WAITING_FOR_PARTS' WHERE service_order_id = ?",
      [fx.orderLockStatus]
    );
    await lockConnB.commit();

    const resB = await waitingItemReq;
    assert.equal(resB.status, 409);
    assert.equal((await resB.json()).code, 'ORDER_NOT_IN_SERVICE');

    const [itemAfter] = await pool.query(
      'SELECT work_status, labor_minutes FROM service_order_items WHERE item_id = ?',
      [fx.itemLockStatus]
    );
    assert.equal(itemAfter[0].work_status, 'PLANNED');
    assert.equal(itemAfter[0].labor_minutes, null);
  } finally {
    lockConnB.release();
  }
});
