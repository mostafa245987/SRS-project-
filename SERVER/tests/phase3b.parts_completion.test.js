const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP3BPass!2026';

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
      "SELECT user_id FROM users WHERE username LIKE 'test_p3b_%'"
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
          await conn.query('DELETE FROM stock_movements WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM part_usage WHERE service_order_id IN (?)', [orderIds]);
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
      await conn.query('DELETE FROM stock_movements WHERE performed_by IN (?)', [userIds]);
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }
    await conn.query("DELETE FROM stock_movements WHERE part_id IN (SELECT part_id FROM spare_parts WHERE part_number LIKE 'TEST-P3B-%')");
    await conn.query("DELETE FROM spare_parts WHERE part_number LIKE 'TEST-P3B-%'");
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_P3B_%'");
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

    // Filler users guarantee user_id !== employee_id for test_p3b_adv and test_p3b_tech1!
    await insertUser('test_p3b_pad1', 'CUSTOMER');
    await insertUser('test_p3b_pad2', 'CUSTOMER');
    await insertUser('test_p3b_pad3', 'CUSTOMER');

    const advUid = await insertUser('test_p3b_adv', 'SERVICE_ADVISOR');
    const tech1Uid = await insertUser('test_p3b_tech1', 'TECHNICIAN');
    const tech2Uid = await insertUser('test_p3b_tech2', 'TECHNICIAN');
    const custUid = await insertUser('test_p3b_cust', 'CUSTOMER');

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3B Adv', 'SERVICE_ADVISOR', 'test_p3b_adv@test.local', 1)",
      [advUid]
    );
    const [t1Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3B Tech 1', 'TECHNICIAN', 'test_p3b_tech1@test.local', 1)",
      [tech1Uid]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3B Tech 2', 'TECHNICIAN', 'test_p3b_tech2@test.local', 1)",
      [tech2Uid]
    );

    assert.notEqual(tech1Uid, Number(t1Emp.insertId));
    assert.notEqual(advUid, Number(advEmp.insertId));

    const [cust] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P3B Customer', '01940000001', 'test_p3b_cust@test.local', 1)",
      [custUid]
    );
    const [veh] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP3B 401', 'Peugeot', '3008', 2023, 21000, 1)",
      [cust.insertId]
    );

    const [st1] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3B_SVC1', 'Brake rotor service', 600.00, 1)"
    );
    const [stHalf] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3B_HALF', 'Half-unit precision service', 10.01, 1)"
    );

    const [partMain] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P3B-ROTOR', 'Ventilated Brake Rotor', 450.00, 0, 2, 1)"
    );
    const [partInactive] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P3B-OFF', 'Discontinued Gasket', 90.00, 0, 1, 0)"
    );
    const [partSp] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P3B-SP', 'SP Direct Verification Part', 100.00, 10, 2, 1)"
    );
    const [partRace] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P3B-RACE', 'Scarce Sensor', 300.00, 2, 1, 1)"
    );

    const makeOrder = async (estimatedCost, problem, receivedAt = '2026-12-12 14:00:00') => {
      const [r] = await conn.query(
        `INSERT INTO service_orders
          (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
           reported_problem, status, estimated_cost, estimate_approved,
           estimated_completion, is_archived)
         VALUES (?, ?, ?, ?, 21000, ?, 'IN_SERVICE', ?, 1,
           '2026-12-15 16:00:00', 0)`,
        [veh.insertId, cust.insertId, advEmp.insertId, receivedAt, problem, estimatedCost]
      );
      const oid = Number(r.insertId);
      await conn.query(
        'INSERT INTO technician_assignments (service_order_id, technician_id, assigned_by) VALUES (?, ?, ?)',
        [oid, t1Emp.insertId, advEmp.insertId]
      );
      return oid;
    };

    // Main flow order has the newest received_at so GET /customer/home returns it!
    // Quoted estimated_cost = 9999.00 (intentionally != actuals 600 + 2*450 = 1500.00!)
    const mainOrderId = await makeOrder(
      '9999.00',
      'P3B main parts and completion flow',
      '2026-12-12 15:00:00'
    );
    const [mainItem] = await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 600.00, 'PLANNED')`,
      [mainOrderId, st1.insertId]
    );
    await conn.query(
      `INSERT INTO estimate_revisions
        (service_order_id, version_number, version_hash, currency,
         services_subtotal_cents, parts_subtotal_cents, total_cents, items_snapshot, created_by)
       VALUES (?, 1, ?, 'EGP', 60000, 939900, 999900, '[]', ?)`,
      [mainOrderId, 'f'.repeat(64), advUid]
    );

    // Rounding precision order: two DONE lines of 0.50 x 10.01 => exact 10.01 (not 10.02)!
    const roundOrderId = await makeOrder('500.00', 'P3B single final rounding test');
    await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 0.50, 10.01, 'DONE'), (?, ?, 0.50, 10.01, 'DONE')`,
      [roundOrderId, stHalf.insertId, roundOrderId, stHalf.insertId]
    );

    // Empty / all-cancelled checklist order (Safeguard 1)
    const emptyChecklistOrderId = await makeOrder('100.00', 'P3B empty checklist gate');
    await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 100.00, 'CANCELLED')`,
      [emptyChecklistOrderId, st1.insertId]
    );

    // Concurrency orders
    const spOrderId = await makeOrder('200.00', 'P3B sp_use_part direct test');
    const raceIssueOrderId = await makeOrder('600.00', 'P3B concurrent issue race');
    const raceCompleteOrderId = await makeOrder('600.00', 'P3B complete vs request race');
    await conn.query(
      `INSERT INTO service_order_items (service_order_id, service_type_id, quantity, price_charged, work_status)
       VALUES (?, ?, 1.00, 600.00, 'DONE')`,
      [raceCompleteOrderId, st1.insertId]
    );

    fx = {
      advUid,
      advEmpId: Number(advEmp.insertId),
      tech1Uid,
      tech1EmpId: Number(t1Emp.insertId),
      partMainId: Number(partMain.insertId),
      partInactiveId: Number(partInactive.insertId),
      partSpId: Number(partSp.insertId),
      partRaceId: Number(partRace.insertId),
      mainOrderId,
      mainItemId: Number(mainItem.insertId),
      roundOrderId,
      emptyChecklistOrderId,
      spOrderId,
      raceIssueOrderId,
      raceCompleteOrderId,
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

test('Direct sp_use_part verification on isolated fixtures (1 of 2 and 2 of 2) documents MySQL SET evaluation behavior without touching SQL dump', async () => {
  const [pu1Res] = await pool.query(
    `INSERT INTO part_usage
      (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status)
     VALUES (?, ?, ?, 2, 0, 100.00, 'AVAILABLE')`,
    [fx.spOrderId, fx.partSpId, fx.tech1EmpId]
  );
  const pu1Id = Number(pu1Res.insertId);

  // Issue 1 of 2 via sp_use_part
  await pool.query('CALL sp_use_part(?, 1, ?)', [pu1Id, fx.tech1Uid]);
  const [pu1After] = await pool.query(
    'SELECT quantity_requested, quantity_used, status FROM part_usage WHERE part_usage_id = ?',
    [pu1Id]
  );
  assert.equal(Number(pu1After[0].quantity_used), 1);
  // Documented MySQL left-to-right SET bug in sp_use_part: 1 + 1 == 2 evaluates TRUE, setting status='USED' on 1 of 2!
  assert.equal(pu1After[0].status, 'USED');

  const [pu2Res] = await pool.query(
    `INSERT INTO part_usage
      (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status)
     VALUES (?, ?, ?, 2, 0, 100.00, 'AVAILABLE')`,
    [fx.spOrderId, fx.partSpId, fx.tech1EmpId]
  );
  const pu2Id = Number(pu2Res.insertId);

  // Issue 2 of 2 via sp_use_part
  await pool.query('CALL sp_use_part(?, 2, ?)', [pu2Id, fx.tech1Uid]);
  const [pu2After] = await pool.query(
    'SELECT quantity_requested, quantity_used, status FROM part_usage WHERE part_usage_id = ?',
    [pu2Id]
  );
  assert.equal(Number(pu2After[0].quantity_used), 2);
  // Documented MySQL left-to-right SET bug in sp_use_part: 2 + 2 == 2 evaluates FALSE, leaving status='AVAILABLE' on 2 of 2!
  assert.equal(pu2After[0].status, 'AVAILABLE');

  const [spStock] = await pool.query(
    'SELECT quantity_in_stock FROM spare_parts WHERE part_id = ?',
    [fx.partSpId]
  );
  assert.equal(Number(spStock[0].quantity_in_stock), 7); // 10 - 1 - 2
  const [spMovs] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM stock_movements WHERE part_id = ? AND movement_type = 'USAGE'",
    [fx.partSpId]
  );
  assert.equal(Number(spMovs[0].cnt), 2);
});

test('Full Phase 3B flow: unavailable -> WAITING_FOR_PARTS -> restock/available -> combined-demand resume -> stockout pause-again -> full issue -> actuals completion + distinct FK IDs', async () => {
  const adv = await loginAs('test_p3b_adv');
  const t1 = await loginAs('test_p3b_tech1');
  const t2 = await loginAs('test_p3b_tech2');
  const cust = await loginAs('test_p3b_cust');

  // RBAC: inactive part restock rejected (404); tech/cust rejected (403); advisor rejected on /complete (403)
  assert.equal(
    (await fetch(`${baseUrl}/api/v1/advisor/parts/${fx.partInactiveId}/restock`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantity: 5 }),
    })).status,
    404
  );
  assert.equal(
    (await fetch(`${baseUrl}/api/v1/advisor/parts/${fx.partMainId}/restock`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantity: 5 }),
    })).status,
    403
  );
  assert.equal(
    (await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/complete`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adv.token}` },
    })).status,
    403
  );
  assert.equal(
    (await fetch(`${baseUrl}/api/v1/service-orders/9999999/complete`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t2.token}` },
    })).status,
    403
  );

  // Technician GET /parts omits unitPrice
  const techPartsRaw = await (
    await fetch(`${baseUrl}/api/v1/parts`, { headers: { Authorization: `Bearer ${t1.token}` } })
  ).text();
  assert.ok(!techPartsRaw.includes('unitPrice'));
  assert.ok(!techPartsRaw.includes('450.00'));

  // 1. Tech1 requests 2 rotors (stock=0) -> UNAVAILABLE + WAITING_FOR_PARTS + estimated_completion=NULL + 0 USAGE
  const req1 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      partId: fx.partMainId,
      quantityRequested: 2,
      notes: 'INTERNAL_PART_NOTE_P3B',
    }),
  });
  assert.equal(req1.status, 201);
  const req1Body = await req1.json();
  assert.equal(req1Body.orderStatus, 'WAITING_FOR_PARTS');
  assert.equal(req1Body.partUsage.status, 'UNAVAILABLE');
  const puMainId = req1Body.partUsage.partUsageId;

  // Verify distinct user_id !== employee_id FKs on part_usage & status_history
  const [puDb] = await pool.query(
    'SELECT requested_by FROM part_usage WHERE part_usage_id = ?',
    [puMainId]
  );
  assert.equal(Number(puDb[0].requested_by), fx.tech1EmpId);
  const [shWait] = await pool.query(
    "SELECT changed_by FROM status_history WHERE service_order_id = ? AND new_status = 'WAITING_FOR_PARTS'",
    [fx.mainOrderId]
  );
  assert.equal(shWait.length, 1);
  assert.equal(Number(shWait[0].changed_by), fx.tech1Uid);

  // Customer Home shows WAITING_FOR_PARTS, null ETA, waitingReasonLabel, and ZERO internal notes
  const custWaitRaw = await (
    await fetch(`${baseUrl}/api/v1/customer/home`, { headers: { Authorization: `Bearer ${cust.token}` } })
  ).text();
  assert.ok(!custWaitRaw.includes('INTERNAL_PART_NOTE_P3B'));
  const custWait = JSON.parse(custWaitRaw);
  assert.equal(custWait.activeOrder.status, 'WAITING_FOR_PARTS');
  assert.equal(custWait.activeOrder.estimatedCompletion, null);
  assert.ok(custWait.activeOrder.waitingReasonLabel.includes('Ventilated Brake Rotor'));

  // 2. Advisor restocks 2 (PURCHASE movement, performed_by = advUid) & marks available -> still 0 USAGE!
  const restock1 = await fetch(`${baseUrl}/api/v1/advisor/parts/${fx.partMainId}/restock`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ quantity: 2, notes: 'Supplier delivery' }),
  });
  assert.equal(restock1.status, 200);
  const [mvPurchase] = await pool.query(
    "SELECT movement_type, quantity_change, performed_by FROM stock_movements WHERE part_id = ? AND movement_type = 'PURCHASE'",
    [fx.partMainId]
  );
  assert.equal(mvPurchase.length, 1);
  assert.equal(Number(mvPurchase[0].performed_by), fx.advUid);

  const markAvail = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/mark-available`,
    { method: 'PATCH', headers: { Authorization: `Bearer ${adv.token}` } }
  );
  assert.equal(markAvail.status, 200);

  // Also test Safeguard 6 combined demand on resume: add a second AVAILABLE request of 1 rotor (combined=3 > stock=2) -> 409 INSUFFICIENT_STOCK!
  const [puExtraRes] = await pool.query(
    `INSERT INTO part_usage (service_order_id, part_id, requested_by, quantity_requested, quantity_used, unit_price_charged, status)
     VALUES (?, ?, ?, 1, 0, 450.00, 'AVAILABLE')`,
    [fx.mainOrderId, fx.partMainId, fx.tech1EmpId]
  );
  const puExtraId = Number(puExtraRes.insertId);

  const resumeShort = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/resume`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(resumeShort.status, 409);
  assert.equal((await resumeShort.json()).code, 'INSUFFICIENT_STOCK');

  // Cancel the extra pre-issue request (usedQty=0) -> succeeds; now combined demand=2 <= stock=2!
  const cancelExtra = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puExtraId}/cancel`,
    { method: 'PATCH', headers: { Authorization: `Bearer ${t1.token}` } }
  );
  assert.equal(cancelExtra.status, 200);

  // 3. Resume WAITING_FOR_PARTS -> IN_SERVICE (estimated_completion stays NULL, waitingReasonLabel becomes NULL, 0 USAGE!)
  const resumeOk = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/resume`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(resumeOk.status, 200);
  const resumed = await resumeOk.json();
  assert.equal(resumed.status, 'IN_SERVICE');
  assert.equal(resumed.estimatedCompletion, null);

  const custResumed = await (
    await fetch(`${baseUrl}/api/v1/customer/home`, { headers: { Authorization: `Bearer ${cust.token}` } })
  ).json();
  assert.equal(custResumed.activeOrder.waitingReasonLabel, null);

  const [usageBeforeIssue] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM stock_movements WHERE part_id = ? AND movement_type = 'USAGE'",
    [fx.partMainId]
  );
  assert.equal(Number(usageBeforeIssue[0].cnt), 0);

  // 4. Safeguard 6 stockout before issue -> 409 INSUFFICIENT_STOCK (0 stock deducted, 0 USAGE) -> mark-unavailable pauses order again!
  await pool.query('UPDATE spare_parts SET quantity_in_stock = 1 WHERE part_id = ?', [fx.partMainId]);
  const issueFail = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/issue`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 2 }),
    }
  );
  assert.equal(issueFail.status, 409);
  assert.equal((await issueFail.json()).code, 'INSUFFICIENT_STOCK');
  const [usageAfterFail] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM stock_movements WHERE part_id = ? AND movement_type = 'USAGE'",
    [fx.partMainId]
  );
  assert.equal(Number(usageAfterFail[0].cnt), 0);

  // Explicit pause-again on stockout
  const pauseAgain = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/mark-unavailable`,
    { method: 'PATCH', headers: { Authorization: `Bearer ${t1.token}` } }
  );
  assert.equal(pauseAgain.status, 200);
  assert.equal((await pauseAgain.json()).orderStatus, 'WAITING_FOR_PARTS');

  // Restock +1 (now stock=2), mark available, resume again
  await fetch(`${baseUrl}/api/v1/advisor/parts/${fx.partMainId}/restock`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ quantity: 1 }),
  });
  assert.equal(
    (await fetch(
      `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/mark-available`,
      { method: 'PATCH', headers: { Authorization: `Bearer ${adv.token}` } }
    )).status,
    200
  );
  assert.equal(
    (await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/resume`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}` },
    })).status,
    200
  );

  // 5. Partial issue rejected (400 PARTIAL_ISSUE_NOT_SUPPORTED); Full issue succeeds (1 USAGE, stock=0, USED); Repeated issue -> 409; Cancel after issue -> 409
  const partialRes = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/issue`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 1 }),
    }
  );
  assert.equal(partialRes.status, 400);
  assert.equal((await partialRes.json()).code, 'PARTIAL_ISSUE_NOT_SUPPORTED');

  const issueOk = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/issue`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 2 }),
    }
  );
  assert.equal(issueOk.status, 200);
  const issued = await issueOk.json();
  assert.equal(issued.partUsage.quantityUsed, 2);
  assert.equal(issued.partUsage.status, 'USED');

  // Repeated issue -> 409 PART_NOT_ISSUABLE, still 1 USAGE row
  const repeatIssue = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/issue`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 2 }),
    }
  );
  assert.equal(repeatIssue.status, 409);
  assert.equal((await repeatIssue.json()).code, 'PART_NOT_ISSUABLE');

  const [usageRows] = await pool.query(
    "SELECT quantity_change, quantity_after, performed_by FROM stock_movements WHERE part_id = ? AND movement_type = 'USAGE'",
    [fx.partMainId]
  );
  assert.equal(usageRows.length, 1);
  assert.equal(Number(usageRows[0].quantity_change), -2);
  assert.equal(Number(usageRows[0].quantity_after), 0);
  assert.equal(Number(usageRows[0].performed_by), fx.tech1Uid);

  // Cancel after issue -> 409 CANNOT_CANCEL_ISSUED_PART
  const cancelAfter = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/parts/${puMainId}/cancel`,
    { method: 'PATCH', headers: { Authorization: `Bearer ${t1.token}` } }
  );
  assert.equal(cancelAfter.status, 409);
  assert.equal((await cancelAfter.json()).code, 'CANNOT_CANCEL_ISSUED_PART');

  // 6. Completion gates: empty/all-cancelled checklist -> 409; incomplete checklist -> 409; DONE checklist -> 200 COMPLETED with final_cost from actuals (1500.00 != quote 9999.00)!
  const emptyComp = await fetch(
    `${baseUrl}/api/v1/service-orders/${fx.emptyChecklistOrderId}/complete`,
    { method: 'POST', headers: { Authorization: `Bearer ${t1.token}` } }
  );
  assert.equal(emptyComp.status, 409);
  assert.equal((await emptyComp.json()).code, 'CHECKLIST_INCOMPLETE');

  const incComp = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/complete`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(incComp.status, 409);
  assert.equal((await incComp.json()).code, 'CHECKLIST_INCOMPLETE');

  // Advance mainItem PLANNED -> IN_PROGRESS -> DONE
  await fetch(`${baseUrl}/api/v1/technician/orders/${fx.mainOrderId}/items/${fx.mainItemId}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'IN_PROGRESS' }),
  });
  await fetch(`${baseUrl}/api/v1/technician/orders/${fx.mainOrderId}/items/${fx.mainItemId}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ workStatus: 'DONE' }),
  });

  const compRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/complete`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(compRes.status, 200);
  const compRaw = await compRes.text();
  assert.ok(!compRaw.includes('1500')); // Technician DTO exposes zero financial totals!

  // Verify DB: COMPLETED, completed_at set, final_cost=1500.00 (actuals), estimated_cost=9999.00 (untouched!)
  const [ordAfter] = await pool.query(
    'SELECT status, completed_at, final_cost, estimated_cost FROM service_orders WHERE service_order_id = ?',
    [fx.mainOrderId]
  );
  assert.equal(ordAfter[0].status, 'COMPLETED');
  assert.ok(ordAfter[0].completed_at !== null);
  assert.equal(String(ordAfter[0].final_cost), '1500.00');
  assert.equal(String(ordAfter[0].estimated_cost), '9999.00');

  const custComp = await (
    await fetch(`${baseUrl}/api/v1/customer/home`, { headers: { Authorization: `Bearer ${cust.token}` } })
  ).json();
  assert.equal(custComp.activeOrder.waitingReasonLabel, null);
});

test('Safeguard 7: exact 10^-4 final_cost summation with single final rounding (two 0.50 x EGP 10.01 lines => 10.01, not 10.02)', async () => {
  const t1 = await loginAs('test_p3b_tech1');

  const res = await fetch(`${baseUrl}/api/v1/service-orders/${fx.roundOrderId}/complete`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(res.status, 200);

  const [ord] = await pool.query(
    'SELECT status, final_cost, estimated_cost FROM service_orders WHERE service_order_id = ?',
    [fx.roundOrderId]
  );
  assert.equal(ord[0].status, 'COMPLETED');
  assert.equal(String(ord[0].final_cost), '10.01');
  assert.equal(String(ord[0].estimated_cost), '500.00');
});

test('Concurrency: simultaneous full-issue requests serialize ([200, 409], 1 USAGE, non-negative stock) and complete vs new part request serializes cleanly', async () => {
  const t1 = await loginAs('test_p3b_tech1');

  // Request 2 units of partRace (stock=2 -> AVAILABLE)
  const reqRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.raceIssueOrderId}/parts`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ partId: fx.partRaceId, quantityRequested: 2 }),
  });
  assert.equal(reqRes.status, 201);
  const puId = (await reqRes.json()).partUsage.partUsageId;

  // Simultaneous full-issue race
  const [i1, i2] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceIssueOrderId}/parts/${puId}/issue`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 2 }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceIssueOrderId}/parts/${puId}/issue`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ quantityToUse: 2 }),
    }),
  ]);
  assert.deepEqual([i1.status, i2.status].sort(), [200, 409]);

  const [raceStock] = await pool.query(
    'SELECT quantity_in_stock FROM spare_parts WHERE part_id = ?',
    [fx.partRaceId]
  );
  assert.equal(Number(raceStock[0].quantity_in_stock), 0);
  const [raceMovs] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM stock_movements WHERE part_id = ? AND movement_type = 'USAGE'",
    [fx.partRaceId]
  );
  assert.equal(Number(raceMovs[0].cnt), 1);

  // Race: complete vs new part request on raceCompleteOrderId
  const [cRes, pRes] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceCompleteOrderId}/complete`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}` },
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${fx.raceCompleteOrderId}/parts`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ partId: fx.partRaceId, quantityRequested: 1 }),
    }),
  ]);
  assert.ok(
    (cRes.status === 200 && pRes.status === 409) ||
      (pRes.status === 201 && cRes.status === 409),
    `Unexpected complete-vs-part race: complete=${cRes.status}, part=${pRes.status}`
  );
});
