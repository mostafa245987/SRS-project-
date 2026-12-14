const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP2CPass!2026';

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
      "SELECT user_id FROM users WHERE username LIKE 'test_p2c_%'"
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
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_P2C_%'");
    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function createPendingOrder(conn, label) {
  const [res] = await conn.query(
    `INSERT INTO service_orders
      (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
       reported_problem, inspection_findings, status, estimated_cost,
       estimate_approved, estimated_completion, is_archived)
     VALUES (?, ?, ?, '2026-12-12 10:00:00', 30000, ?, 'INTERNAL_P2C_FINDINGS',
       'PENDING', 0.00, NULL, '2026-12-13 15:00:00', 0)`,
    [fx.vehicleId, fx.customerId, fx.advEmpId, label]
  );
  return Number(res.insertId);
}

async function publishAndApproveV1(advToken, custToken, orderId) {
  const pubRes = await fetch(`${baseUrl}/api/v1/service-orders/${orderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${advToken}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      customerNotes: 'PRIVATE_CUSTOMER_NOTE_P2C',
      items: [
        { lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '850.00' },
      ],
    }),
  });
  assert.equal(pubRes.status, 200);
  const { estimate: v1 } = await pubRes.json();

  const decRes = await fetch(`${baseUrl}/api/v1/service-orders/${orderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      versionNumber: v1.versionNumber,
      versionHash: v1.versionHash,
      decision: 'APPROVED',
    }),
  });
  assert.equal(decRes.status, 200);
  return v1;
}

before(async () => {
  await cleanupFixture();

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const pwHash = hashPassword(TEST_PW);

    const insertUser = async (username, role, isActive = 1) => {
      const [r] = await conn.query(
        'INSERT INTO users (username, email, password_hash, role, is_active) VALUES (?, ?, ?, ?, ?)',
        [username, `${username}@test.local`, pwHash, role, isActive]
      );
      return Number(r.insertId);
    };

    const advUid = await insertUser('test_p2c_adv', 'SERVICE_ADVISOR', 1);
    const tech1Uid = await insertUser('test_p2c_tech1', 'TECHNICIAN', 1);
    const tech2Uid = await insertUser('test_p2c_tech2', 'TECHNICIAN', 1);
    const inactiveTechUid = await insertUser('test_p2c_tech_off', 'TECHNICIAN', 0);
    const custUid = await insertUser('test_p2c_cust', 'CUSTOMER', 1);

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2C Adv', 'SERVICE_ADVISOR', 'test_p2c_adv@test.local', 1)",
      [advUid]
    );
    const [t1Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2C Tech 1', 'TECHNICIAN', 'test_p2c_tech1@test.local', 1)",
      [tech1Uid]
    );
    const [t2Emp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2C Tech 2', 'TECHNICIAN', 'test_p2c_tech2@test.local', 1)",
      [tech2Uid]
    );
    const [tOffEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P2C Tech Off', 'TECHNICIAN', 'test_p2c_tech_off@test.local', 1)",
      [inactiveTechUid]
    );

    const [cust] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P2C Customer', '01920000001', 'test_p2c_cust@test.local', 1)",
      [custUid]
    );
    const [veh] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP2C 101', 'Kia', 'Cerato', 2023, 30000, 1)",
      [cust.insertId]
    );
    const [st1] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P2C_INSPECTION', 'Full check', 850.00, 1)"
    );
    const [st2] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P2C_BRAKES', 'Brake pad service', 1100.00, 1)"
    );

    fx = {
      advEmpId: Number(advEmp.insertId),
      tech1EmpId: Number(t1Emp.insertId),
      tech1UserId: tech1Uid,
      tech2EmpId: Number(t2Emp.insertId),
      inactiveTechEmpId: Number(tOffEmp.insertId),
      customerId: Number(cust.insertId),
      vehicleId: Number(veh.insertId),
      st1Id: Number(st1.insertId),
      st2Id: Number(st2.insertId),
    };

    fx.mainOrderId = await createPendingOrder(conn, 'P2C main workflow');
    const [inSvc] = await conn.query(
      `INSERT INTO service_orders
        (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
         reported_problem, status, estimated_cost, estimate_approved, is_archived)
       VALUES (?, ?, ?, '2026-12-12 09:00:00', 30000, 'Already in service', 'IN_SERVICE', 500.00, 1, 0)`,
      [fx.vehicleId, fx.customerId, fx.advEmpId]
    );
    fx.inServiceOrderId = Number(inSvc.insertId);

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

test('FR-08: advisor lists active technicians, assigns & reassigns PENDING order, enforces RBAC and preserves status/ETA/approval', async () => {
  const adv = await loginAs('test_p2c_adv');
  const t1 = await loginAs('test_p2c_tech1');
  const t2 = await loginAs('test_p2c_tech2');
  const cust = await loginAs('test_p2c_cust');

  // Non-advisors receive 403 on GET /advisor/technicians and PUT /assignment (before order lookup)
  for (const tok of [t1.token, cust.token]) {
    const listDeny = await fetch(`${baseUrl}/api/v1/advisor/technicians`, {
      headers: { Authorization: `Bearer ${tok}` },
    });
    assert.equal(listDeny.status, 403);

    const assignDeny = await fetch(`${baseUrl}/api/v1/service-orders/999999/assignment`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${tok}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ technicianId: fx.tech1EmpId }),
    });
    assert.equal(assignDeny.status, 403);
  }

  // Advisor gets active technicians (includes test_p2c_tech1 & tech2, excludes inactive user)
  const listRes = await fetch(`${baseUrl}/api/v1/advisor/technicians`, {
    headers: { Authorization: `Bearer ${adv.token}` },
  });
  assert.equal(listRes.status, 200);
  const { technicians } = await listRes.json();
  assert.ok(technicians.some((t) => t.employeeId === fx.tech1EmpId));
  assert.ok(technicians.some((t) => t.employeeId === fx.tech2EmpId));
  assert.ok(!technicians.some((t) => t.employeeId === fx.inactiveTechEmpId));

  // Invalid / inactive / non-technician targets rejected with 400
  for (const badId of [fx.inactiveTechEmpId, fx.advEmpId, 999999]) {
    const badRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/assignment`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ technicianId: badId }),
    });
    assert.equal(badRes.status, 400);
  }

  // Non-PENDING order rejected with 409
  const nonPendRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.inServiceOrderId}/assignment`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ technicianId: fx.tech1EmpId }),
  });
  assert.equal(nonPendRes.status, 409);

  // Assign tech1 to mainOrderId
  const assign1 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/assignment`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ technicianId: fx.tech1EmpId }),
  });
  assert.equal(assign1.status, 200);
  const ord1 = await assign1.json();
  assert.equal(ord1.status, 'PENDING');
  assert.equal(ord1.estimateApproved, null);
  assert.equal(ord1.estimatedCompletion, '2026-12-13T15:00:00.000Z');
  assert.equal(ord1.assignedTechnician.employeeId, fx.tech1EmpId);

  // Reassign from tech1 -> tech2: tech1 immediately gets 403 on read & start
  const assign2 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/assignment`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ technicianId: fx.tech2EmpId }),
  });
  assert.equal(assign2.status, 200);
  assert.equal((await assign2.json()).assignedTechnician.employeeId, fx.tech2EmpId);

  const t1Read = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}`, {
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(t1Read.status, 403);

  const t1Start = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(t1Start.status, 403);

  // Reassign back to tech1 for subsequent approval-gate tests
  const assignBack = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/assignment`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ technicianId: fx.tech1EmpId }),
  });
  assert.equal(assignBack.status, 200);

  // Verify technician still gets 403 on /details
  const techDetails = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/details`, {
    headers: { Authorization: `Bearer ${t2.token}` },
  });
  assert.equal(techDetails.status, 403);
});

test('Approval-gated PENDING -> IN_SERVICE: blocks no estimate, declined estimate, and unapproved v2; succeeds after latest approval with 1 status_history row and zero financial leakage', async () => {
  const adv = await loginAs('test_p2c_adv');
  const t1 = await loginAs('test_p2c_tech1');
  const t2 = await loginAs('test_p2c_tech2');
  const cust = await loginAs('test_p2c_cust');

  // 1. No estimate yet -> 409 ESTIMATE_NOT_APPROVED
  const noEstStart = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(noEstStart.status, 409);
  assert.equal((await noEstStart.json()).code, 'ESTIMATE_NOT_APPROVED');

  // 2. Publish v1 & customer DECLINES -> still 409 ESTIMATE_NOT_APPROVED
  const pubV1 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: 0,
      customerNotes: 'PRIVATE_CUSTOMER_NOTE_P2C',
      items: [{ lineType: 'SERVICE', serviceTypeId: fx.st1Id, quantity: '1', unitPrice: '850.00' }],
    }),
  });
  assert.equal(pubV1.status, 200);
  const { estimate: v1 } = await pubV1.json();

  const decV1 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ versionNumber: v1.versionNumber, versionHash: v1.versionHash, decision: 'DECLINED' }),
  });
  assert.equal(decV1.status, 200);

  const declinedStart = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(declinedStart.status, 409);
  assert.equal((await declinedStart.json()).code, 'ESTIMATE_NOT_APPROVED');

  // 3. Publish v2 -> customer approves v2 -> publish v3 (unapproved) -> must block start!
  const pubV2 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v1.versionNumber,
      expectedVersionHash: v1.versionHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: v1.items[0].serviceOrderItemId,
          quantity: '1',
          unitPrice: '900.00',
        },
      ],
    }),
  });
  const { estimate: v2 } = await pubV2.json();
  await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ versionNumber: v2.versionNumber, versionHash: v2.versionHash, decision: 'APPROVED' }),
  });

  const pubV3 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      expectedVersionNumber: v2.versionNumber,
      expectedVersionHash: v2.versionHash,
      items: [
        {
          lineType: 'SERVICE',
          serviceTypeId: fx.st1Id,
          serviceOrderItemId: v2.items[0].serviceOrderItemId,
          quantity: '1',
          unitPrice: '950.00',
        },
      ],
    }),
  });
  const { estimate: v3 } = await pubV3.json();

  // Check technician DTO before v3 approval: estimateApproved=false, zero financial leakage
  const techListRaw = await (
    await fetch(`${baseUrl}/api/v1/technician/orders`, {
      headers: { Authorization: `Bearer ${t1.token}` },
    })
  ).text();
  assert.ok(!techListRaw.includes('950.00'));
  assert.ok(!techListRaw.includes('PRIVATE_CUSTOMER_NOTE_P2C'));
  const techOrderBefore = JSON.parse(techListRaw).orders.find(
    (o) => o.serviceOrderId === fx.mainOrderId
  );
  assert.equal(techOrderBefore.estimateApproved, false);
  assert.deepEqual(techOrderBefore.allowedNextStatuses, []);

  // Unapproved v3 start -> 409 ESTIMATE_NOT_APPROVED
  const v3UnapprovedStart = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(v3UnapprovedStart.status, 409);
  assert.equal((await v3UnapprovedStart.json()).code, 'ESTIMATE_NOT_APPROVED');

  // 4. Customer approves v3 -> unassigned tech2 STILL gets 403 -> assigned tech1 starts successfully!
  const appV3 = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/estimate/decision`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${cust.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ versionNumber: v3.versionNumber, versionHash: v3.versionHash, decision: 'APPROVED' }),
  });
  assert.equal(appV3.status, 200);

  // Unassigned tech2 gets 403 (never leaks approved/pending state)
  const unassignedStart = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t2.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(unassignedStart.status, 403);

  // Shared estimateApproved check on GET /service-orders/:id (technician branch)
  const singleRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}`, {
    headers: { Authorization: `Bearer ${t1.token}` },
  });
  assert.equal(singleRes.status, 200);
  const singleBody = await singleRes.json();
  assert.equal(singleBody.estimateApproved, true);
  assert.deepEqual(singleBody.allowedNextStatuses, ['IN_SERVICE']);

  // Assigned technician starts order -> 200 IN_SERVICE, 1 status_history row.
  const startRes = await fetch(`${baseUrl}/api/v1/service-orders/${fx.mainOrderId}/status`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
  });
  assert.equal(startRes.status, 200);
  const started = await startRes.json();
  assert.equal(started.status, 'IN_SERVICE');

  const [hist] = await pool.query(
    'SELECT old_status, new_status, changed_by FROM status_history WHERE service_order_id = ?',
    [fx.mainOrderId]
  );
  assert.equal(hist.length, 1);
  assert.equal(hist[0].old_status, 'PENDING');
  assert.equal(hist[0].new_status, 'IN_SERVICE');
  assert.equal(Number(hist[0].changed_by), fx.tech1UserId);
});

test('Concurrency races: both orderings vs reassignment, both orderings vs quote publication, and two simultaneous start requests', async () => {
  const adv = await loginAs('test_p2c_adv');
  const t1 = await loginAs('test_p2c_tech1');
  const cust = await loginAs('test_p2c_cust');

  const conn = await pool.getConnection();
  let orderReassignA, orderReassignB, orderQuoteA, orderQuoteB, orderDoubleStart;
  try {
    orderReassignA = await createPendingOrder(conn, 'Race reassign A');
    orderReassignB = await createPendingOrder(conn, 'Race reassign B');
    orderQuoteA = await createPendingOrder(conn, 'Race quote A');
    orderQuoteB = await createPendingOrder(conn, 'Race quote B');
    orderDoubleStart = await createPendingOrder(conn, 'Race double start');
  } finally {
    conn.release();
  }

  // Prepare all 5 orders: assign tech1 + publish & approve v1
  const v1Map = {};
  for (const oid of [orderReassignA, orderReassignB, orderQuoteA, orderQuoteB, orderDoubleStart]) {
    const a = await fetch(`${baseUrl}/api/v1/service-orders/${oid}/assignment`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ technicianId: fx.tech1EmpId }),
    });
    assert.equal(a.status, 200);
    v1Map[oid] = await publishAndApproveV1(adv.token, cust.token, oid);
  }

  // 1a. Reassignment before start (concurrent, reassignment fires first)
  const [rReassign1, rStart1] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${orderReassignA}/assignment`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ technicianId: fx.tech2EmpId }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${orderReassignA}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
  ]);
  assert.ok(
    (rReassign1.status === 200 && rStart1.status === 403) ||
      (rStart1.status === 200 && rReassign1.status === 409),
    `Unexpected reassign race A statuses: reassign=${rReassign1.status}, start=${rStart1.status}`
  );

  // 1b. Start before reassignment (concurrent, start fires first)
  const [rStart2, rReassign2] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${orderReassignB}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${orderReassignB}/assignment`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ technicianId: fx.tech2EmpId }),
    }),
  ]);
  assert.ok(
    (rStart2.status === 200 && rReassign2.status === 409) ||
      (rReassign2.status === 200 && rStart2.status === 403),
    `Unexpected reassign race B statuses: start=${rStart2.status}, reassign=${rReassign2.status}`
  );

  // 2a. Quote revision before start
  const qA = v1Map[orderQuoteA];
  const [rQuote1, rQStart1] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${orderQuoteA}/estimate`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        expectedVersionNumber: qA.versionNumber,
        expectedVersionHash: qA.versionHash,
        items: [
          {
            lineType: 'SERVICE',
            serviceTypeId: fx.st1Id,
            serviceOrderItemId: qA.items[0].serviceOrderItemId,
            quantity: '1',
            unitPrice: '999.00',
          },
        ],
      }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${orderQuoteA}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
  ]);
  assert.ok(
    (rQuote1.status === 200 && rQStart1.status === 409) ||
      (rQStart1.status === 200 && rQuote1.status === 409),
    `Unexpected quote race A statuses: quote=${rQuote1.status}, start=${rQStart1.status}`
  );

  // 2b. Start before quote revision
  const qB = v1Map[orderQuoteB];
  const [rQStart2, rQuote2] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${orderQuoteB}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${orderQuoteB}/estimate`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adv.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        expectedVersionNumber: qB.versionNumber,
        expectedVersionHash: qB.versionHash,
        items: [
          {
            lineType: 'SERVICE',
            serviceTypeId: fx.st1Id,
            serviceOrderItemId: qB.items[0].serviceOrderItemId,
            quantity: '1',
            unitPrice: '999.00',
          },
        ],
      }),
    }),
  ]);
  assert.ok(
    (rQStart2.status === 200 && rQuote2.status === 409) ||
      (rQuote2.status === 200 && rQStart2.status === 409),
    `Unexpected quote race B statuses: start=${rQStart2.status}, quote=${rQuote2.status}`
  );

  // Verify DB invariant on both quote race orders: never IN_SERVICE with estimate_approved != 1
  for (const oid of [orderQuoteA, orderQuoteB]) {
    const [o] = await pool.query(
      'SELECT status, estimate_approved FROM service_orders WHERE service_order_id = ?',
      [oid]
    );
    if (o[0].status === 'IN_SERVICE') {
      assert.equal(Number(o[0].estimate_approved), 1);
    }
  }

  // 3. Two simultaneous start requests from assigned tech1 -> [200, 409] & exactly 1 status_history row
  const [s1, s2] = await Promise.all([
    fetch(`${baseUrl}/api/v1/service-orders/${orderDoubleStart}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
    fetch(`${baseUrl}/api/v1/service-orders/${orderDoubleStart}/status`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${t1.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ newStatus: 'IN_SERVICE' }),
    }),
  ]);
  assert.deepEqual([s1.status, s2.status].sort(), [200, 409]);

  const [histRows] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM status_history WHERE service_order_id = ?',
    [orderDoubleStart]
  );
  assert.equal(Number(histRows[0].cnt), 1);
});
