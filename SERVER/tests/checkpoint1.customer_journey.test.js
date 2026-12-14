const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const pool = require('../src/db/pool');
const { createApp } = require('../src/app');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestCP1_LocalOnly_#2026';

let server;
let baseUrl;
let advisorToken;
let techToken;
let otherCustToken;

let createdCustomerId;
let createdVehicleId;
let ownerToken;
let ownerUsername = 'test_cp1_owner_new';
let appointmentId;
let convertedOrderId;
let svcTypeId;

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
  return r;
}

async function cleanupFixture() {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [users] = await conn.query(
      "SELECT user_id FROM users WHERE username LIKE 'test_cp1_%'"
    );
    const userIds = users.map((u) => Number(u.user_id));

    const [custs] = await conn.query(
      "SELECT customer_id FROM customers WHERE full_name LIKE 'TEST_CP1_%' OR (user_id IS NOT NULL AND user_id IN (?))",
      [userIds.length > 0 ? userIds : [-1]]
    );
    const custIds = custs.map((c) => Number(c.customer_id));

    if (custIds.length > 0) {
      await conn.query(
        'DELETE FROM customer_activation_tokens WHERE customer_id IN (?)',
        [custIds]
      );
      const [orders] = await conn.query(
        'SELECT service_order_id FROM service_orders WHERE customer_id IN (?)',
        [custIds]
      );
      const orderIds = orders.map((o) => Number(o.service_order_id));
      if (orderIds.length > 0) {
        const [invs] = await conn.query(
          'SELECT invoice_id FROM invoices WHERE service_order_id IN (?)',
          [orderIds]
        );
        const invIds = invs.map((i) => Number(i.invoice_id));
        if (invIds.length > 0) {
          await conn.query('DELETE FROM payments WHERE invoice_id IN (?)', [invIds]);
          await conn.query('DELETE FROM invoices WHERE invoice_id IN (?)', [invIds]);
        }
        await conn.query('DELETE FROM part_usage WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM work_logs WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM service_order_items WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM status_history WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM technician_assignments WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM vehicle_mileage_history WHERE service_order_id IN (?)', [orderIds]);
        await conn.query('DELETE FROM service_orders WHERE service_order_id IN (?)', [orderIds]);
      }
      await conn.query('DELETE FROM appointments WHERE customer_id IN (?)', [custIds]);
      await conn.query('DELETE FROM vehicles WHERE customer_id IN (?)', [custIds]);
      await conn.query('DELETE FROM customers WHERE customer_id IN (?)', [custIds]);
    }

    if (userIds.length > 0) {
      await conn.query('DELETE FROM audit_logs WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_CP1_%'");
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

    const [advU] = await conn.query(
      "INSERT INTO users (username, email, password_hash, role, is_active) VALUES ('test_cp1_adv', 'test_cp1_adv@test.local', ?, 'SERVICE_ADVISOR', 1)",
      [pwHash]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'CP1 Advisor', 'SERVICE_ADVISOR', 'test_cp1_adv@test.local', 1)",
      [advU.insertId]
    );

    const [techU] = await conn.query(
      "INSERT INTO users (username, email, password_hash, role, is_active) VALUES ('test_cp1_tech', 'test_cp1_tech@test.local', ?, 'TECHNICIAN', 1)",
      [pwHash]
    );
    await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'CP1 Tech', 'TECHNICIAN', 'test_cp1_tech@test.local', 1)",
      [techU.insertId]
    );

    const [otherU] = await conn.query(
      "INSERT INTO users (username, email, password_hash, role, is_active) VALUES ('test_cp1_other', 'test_cp1_other@test.local', ?, 'CUSTOMER', 1)",
      [pwHash]
    );
    await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'TEST_CP1_OtherCust', '01960000099', 'test_cp1_other@test.local', 1)",
      [otherU.insertId]
    );

    const [st] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_CP1_SERVICE', 'Full diagnostics', 450.00, 1)"
    );
    svcTypeId = Number(st.insertId);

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

  advisorToken = (await login('test_cp1_adv')).data.token;
  techToken = (await login('test_cp1_tech')).data.token;
  otherCustToken = (await login('test_cp1_other')).data.token;
});

after(async () => {
  if (server) {
    await new Promise((resolve) => server.close(resolve));
  }
  await cleanupFixture();
  await pool.end();
});

describe('Checkpoint 1: Customer Journey (FR-01, FR-02, FR-03, FR-04, FR-15)', () => {
  it('FR-01: advisor registers customer, edits details, provisions single-use expiring activation token (hash-only in DB, never in audit), and owner self-activates', async () => {
    // Non-advisor forbidden
    const techDeny = await req('POST', '/api/v1/advisor/customers', {
      token: techToken,
      body: { fullName: 'TEST_CP1_Deny', phone: '010000' },
    });
    assert.equal(techDeny.status, 403);

    // Advisor creates customer (user_id remains NULL, no auto-linking)
    const createRes = await req('POST', '/api/v1/advisor/customers', {
      token: advisorToken,
      body: {
        fullName: 'TEST_CP1_Owner',
        phone: '01960000001',
        email: 'test_cp1_owner@test.local',
        address: 'Maadi, Cairo',
      },
    });
    assert.equal(createRes.status, 201);
    createdCustomerId = createRes.data.customer.customerId;
    assert.equal(createRes.data.customer.hasLogin, false);

    // Advisor searches and updates customer
    const searchRes = await req('GET', '/api/v1/advisor/customers?q=TEST_CP1_Owner', {
      token: advisorToken,
    });
    assert.equal(searchRes.status, 200);
    assert.ok(searchRes.data.customers.some((c) => c.customerId === createdCustomerId));

    const patchRes = await req('PATCH', `/api/v1/advisor/customers/${createdCustomerId}`, {
      token: advisorToken,
      body: { address: 'New Cairo' },
    });
    assert.equal(patchRes.status, 200);
    assert.equal(patchRes.data.customer.address, 'New Cairo');

    // Advisor issues single-use high-entropy activation token
    const tokRes = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/activation-token`,
      { token: advisorToken }
    );
    assert.equal(tokRes.status, 201);
    const activationToken = tokRes.data.activationToken;
    assert.ok(typeof activationToken === 'string' && activationToken.length >= 24);

    // Verify DB stores ONLY hash, never plaintext token, and audit_logs does NOT contain token
    const [tokRows] = await pool.query(
      'SELECT token_hash, consumed_at FROM customer_activation_tokens WHERE customer_id = ?',
      [createdCustomerId]
    );
    assert.equal(tokRows.length, 1);
    assert.equal(tokRows[0].token_hash.length, 64);
    assert.equal(tokRows[0].token_hash === activationToken, false);
    assert.equal(tokRows[0].consumed_at, null);

    const [auditRows] = await pool.query(
      "SELECT new_values FROM audit_logs WHERE action = 'ACTIVATION_TOKEN_ISSUED' AND entity_id = ?",
      [String(createdCustomerId)]
    );
    assert.equal(auditRows.length, 1);
    assert.equal(JSON.stringify(auditRows[0].new_values).includes(activationToken), false);

    const issue = (token = advisorToken) => req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/activation-token`,
      { token }
    );
    assert.equal((await issue(techToken)).status, 403);
    const invalid = (token) => req('POST', '/api/v1/auth/activate-customer', {
      body: { token, username: ownerUsername, password: TEST_PW }
    });
    const fake = await invalid(require('node:crypto').randomBytes(32).toString('base64url'));
    assert.equal(fake.status, 400);
    assert.equal(fake.data.code, 'INVALID_ACTIVATION_TOKEN');
    await pool.query(
      'UPDATE customer_activation_tokens SET expires_at = NOW() - INTERVAL 1 SECOND WHERE customer_id = ?',
      [createdCustomerId]
    );
    const expired = await invalid(activationToken);
    assert.equal(expired.status, 400);
    assert.equal(expired.data.code, 'INVALID_ACTIVATION_TOKEN');
    const prior = await issue();
    const replacement = await issue();
    assert.equal(prior.status, 201);
    assert.equal(replacement.status, 201);
    const superseded = await invalid(prior.data.activationToken);
    assert.equal(superseded.status, 400);
    assert.equal(superseded.data.code, 'INVALID_ACTIVATION_TOKEN');
    const currentCode = replacement.data.activationToken;

    // Owner activates account with own password
    const ownerPw = 'OwnerChosenPass!2026';
    const actRes = await req('POST', '/api/v1/auth/activate-customer', {
      body: {
        token: currentCode,
        username: ownerUsername,
        password: ownerPw,
      },
    });
    assert.equal(actRes.status, 201);
    assert.equal(actRes.data.activated, true);

    // Reusing the exact same token fails (single-use)
    const reuseRes = await req('POST', '/api/v1/auth/activate-customer', {
      body: {
        token: currentCode,
        username: 'test_cp1_owner_reuse',
        password: ownerPw,
      },
    });
    assert.equal(reuseRes.status, 400);
    assert.equal(reuseRes.data.code, 'INVALID_ACTIVATION_TOKEN');

    // Owner signs in with their own password
    const loginRes = await login(ownerUsername, ownerPw);
    assert.equal(loginRes.status, 200);
    ownerToken = loginRes.data.token;
    assert.equal((await issue()).status, 409);
  });

  it('FR-02: advisor-only vehicle registration with canonicalized duplicate plate & VIN protection (409)', async () => {
    // Customer cannot register vehicles (SRS FR-02: SA only)
    const custDeny = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/vehicles`,
      {
        token: ownerToken,
        body: { plateNumber: 'CP1 100', make: 'Toyota', model: 'Corolla', modelYear: 2022 },
      }
    );
    assert.equal(custDeny.status, 403);

    // Advisor registers vehicle
    const regRes = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/vehicles`,
      {
        token: advisorToken,
        body: {
          plateNumber: '  cp1  9001 ',
          vin: '  jtdcp100000009001 ',
          make: 'Toyota',
          model: 'Corolla',
          modelYear: 2023,
          currentOdometerKm: 12000,
        },
      }
    );
    assert.equal(regRes.status, 201);
    createdVehicleId = regRes.data.vehicle.vehicleId;
    assert.equal(regRes.data.vehicle.plateNumber, 'CP1 9001');
    assert.equal(regRes.data.vehicle.vin, 'JTDCP100000009001');

    // Duplicate plate with different spacing/case/hyphen -> 409 DUPLICATE_PLATE
    const dupPlate = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/vehicles`,
      {
        token: advisorToken,
        body: {
          plateNumber: 'CP1-9001',
          make: 'Honda',
          model: 'Civic',
          modelYear: 2022,
        },
      }
    );
    assert.equal(dupPlate.status, 409);
    assert.equal(dupPlate.data.code, 'DUPLICATE_PLATE');

    // Duplicate VIN with lowercase -> 409 DUPLICATE_VIN
    const dupVin = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/vehicles`,
      {
        token: advisorToken,
        body: {
          plateNumber: 'CP1 9002',
          vin: 'jtdcp100000009001',
          make: 'Honda',
          model: 'Civic',
          modelYear: 2022,
        },
      }
    );
    assert.equal(dupVin.status, 409);
    assert.equal(dupVin.data.code, 'DUPLICATE_VIN');
  });

  it('FR-03 & FR-04: owner books appointment, cross-customer booking denied (403), and concurrent check-in creates EXACTLY ONE PENDING order', async () => {
    // Non-owner customer cannot book for owner's vehicle
    const crossBook = await req('POST', '/api/v1/appointments', {
      token: otherCustToken,
      body: {
        vehicleId: createdVehicleId,
        requestedDatetime: '2026-12-20T09:00:00+02:00',
        problemDescription: 'Cross-customer attempt',
        serviceTypeIds: [svcTypeId],
      },
    });
    assert.equal(crossBook.status, 403);

    // Owner books appointment for their own vehicle
    const bookRes = await req('POST', '/api/v1/appointments', {
      token: ownerToken,
      body: {
        vehicleId: createdVehicleId,
        requestedDatetime: '2026-12-20T09:00:00+02:00',
        problemDescription: 'Scheduled 15k maintenance check',
        serviceTypeIds: [svcTypeId],
      },
    });
    assert.equal(bookRes.status, 201);
    appointmentId = bookRes.data.appointment.appointmentId;
    assert.equal(bookRes.data.appointment.status, 'BOOKED');

    // Concurrent check-in conversion -> exactly ONE 201 and ONE 409 APPOINTMENT_ALREADY_CONVERTED
    const [c1, c2] = await Promise.all([
      req('POST', `/api/v1/appointments/${appointmentId}/checkin`, {
        token: advisorToken,
        body: {
          odometerInKm: 12500,
          estimatedCompletion: '2026-12-20T15:00:00+02:00',
        },
      }),
      req('POST', `/api/v1/appointments/${appointmentId}/checkin`, {
        token: advisorToken,
        body: {
          odometerInKm: 12500,
          estimatedCompletion: '2026-12-20T15:00:00+02:00',
        },
      }),
    ]);

    assert.deepEqual([c1.status, c2.status].sort(), [201, 409]);
    const winner = c1.status === 201 ? c1 : c2;
    const loser = c1.status === 409 ? c1 : c2;
    assert.equal(winner.data.status, 'PENDING');
    assert.equal(loser.data.code, 'APPOINTMENT_ALREADY_CONVERTED');
    convertedOrderId = winner.data.serviceOrderId;
    const orderPath = '/api/v1/service-orders/' + convertedOrderId;
    assert.equal((await req('GET', orderPath, { token: ownerToken })).status, 200);
    assert.equal((await req('GET', orderPath, { token: otherCustToken })).status, 403);

    const [[soCnt]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM service_orders WHERE appointment_id = ?',
      [appointmentId]
    );
    assert.equal(Number(soCnt.cnt), 1);
  });

  it('FR-15 & FR-01 deactivation: owner views vehicles & sanitized history, cross-customer gets 403, and deactivated customer is blocked from login & new intake while history is preserved', async () => {
    // Owner lists own vehicles
    const vehRes = await req('GET', '/api/v1/customer/vehicles', {
      token: ownerToken,
    });
    assert.equal(vehRes.status, 200);
    assert.equal(vehRes.data.vehicles.length, 1);
    assert.equal(vehRes.data.vehicles[0].vehicleId, createdVehicleId);

    // Owner views own vehicle history
    const histRes = await req('GET', `/api/v1/vehicles/${createdVehicleId}/history`, {
      token: ownerToken,
    });
    assert.equal(histRes.status, 200);
    assert.equal(histRes.data.history.length, 1);
    assert.equal(histRes.data.history[0].serviceOrderId, convertedOrderId);
    const serialized = JSON.stringify(histRes.data);
    assert.equal(serialized.includes('work_notes'), false);
    assert.equal(serialized.includes('labor_minutes'), false);
    assert.equal(serialized.includes('idem:'), false);

    // Cross-customer denied 403
    const crossHist = await req('GET', `/api/v1/vehicles/${createdVehicleId}/history`, {
      token: otherCustToken,
    });
    assert.equal(crossHist.status, 403);

    // Advisor can also view vehicle history
    const advHist = await req('GET', `/api/v1/vehicles/${createdVehicleId}/history`, {
      token: advisorToken,
    });
    assert.equal(advHist.status, 200);
    assert.equal(advHist.data.history.length, 1);

    const booking = await req('POST','/api/v1/appointments',{token:advisorToken,
      body:{vehicleId:createdVehicleId,requestedDatetime:'2030-08-15T11:00:00Z',
        problemDescription:'Advisor booking',serviceTypeIds:[svcTypeId]}});
    assert.equal(booking.status,201);
    // Deactivate customer (soft delete preserving orders per NFR-05)
    const deactRes = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/deactivate`,
      { token: advisorToken }
    );
    assert.equal(deactRes.status, 200);
    assert.equal((await req('GET','/api/v1/customer/vehicles',{token:ownerToken})).status,401);
    assert.equal(deactRes.data.isActive, false);
    const ineligible = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/activation-token`,
      { token: advisorToken }
    );
    assert.equal(ineligible.status, 409);
    assert.equal(ineligible.data.code, 'CUSTOMER_INACTIVE');

    // Deactivated customer cannot log in (403 Account disabled)
    const blockedLogin = await login(ownerUsername, 'OwnerChosenPass!2026');
    assert.equal(blockedLogin.status, 403);

    // Deactivated customer cannot have new vehicle registered or new walk-in intake
    const blockedVeh = await req(
      'POST',
      `/api/v1/advisor/customers/${createdCustomerId}/vehicles`,
      {
        token: advisorToken,
        body: { plateNumber: 'CP1 9099', make: 'Nissan', model: 'Sentra', modelYear: 2022 },
      }
    );
    assert.equal(blockedVeh.status, 409);

    // Past service order is preserved in DB (NFR-05)
    const [[preserved]] = await pool.query(
      'SELECT service_order_id FROM service_orders WHERE service_order_id = ?',
      [convertedOrderId]
    );
    assert.ok(preserved);
  });
});
