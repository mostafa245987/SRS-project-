const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const crypto = require('node:crypto');

const pool = require('../src/db/pool');
const { createApp } = require('../src/app');
const { hashPassword } = require('../src/services/authService');

const TEST_PW = 'TestP3C_LocalOnly_#2026';

let server;
let baseUrl;
let advisorToken;
let techToken;
let cust1Token;
let cust2Token;

let advisorUserId;
let advisorEmpId;
let techEmpId;
let cust1Id;
let veh1Id;
let svcTypeId;
let svcTypeZeroId;
let partId;

let orderPaidFlowId;
let orderZeroCostId;
let orderPendingId;
let orderNoInvoiceId;
let orderUnpaidBlockId;
let orderConcurrentPayId;

async function req(method, path, { token, body, headers } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(headers || {}),
    },
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

async function login(username) {
  const r = await req('POST', '/api/v1/auth/login', {
    body: { username, password: TEST_PW },
  });
  assert.equal(r.status, 200, `Login failed for ${username}`);
  return r.data.token;
}

async function cleanupFixture() {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [users] = await conn.query(
      "SELECT user_id FROM users WHERE username LIKE 'test_p3c_%'"
    );
    const userIds = users.map((u) => Number(u.user_id));

    if (userIds.length > 0) {
      const [custs] = await conn.query(
        'SELECT customer_id FROM customers WHERE user_id IN (?)',
        [userIds]
      );
      const custIds = custs.map((c) => Number(c.customer_id));

      if (custIds.length > 0) {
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
          await conn.query('DELETE FROM audit_logs WHERE user_id IN (?)', [userIds]);
          await conn.query('DELETE FROM estimate_decisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM estimate_revisions WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM stock_movements WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM part_usage WHERE service_order_id IN (?)', [orderIds]);
          await conn.query('DELETE FROM work_logs WHERE service_order_id IN (?)', [orderIds]);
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
      await conn.query('DELETE FROM audit_logs WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM stock_movements WHERE performed_by IN (?)', [userIds]);
      await conn.query('DELETE FROM employees WHERE user_id IN (?)', [userIds]);
      await conn.query('DELETE FROM users WHERE user_id IN (?)', [userIds]);
    }

    await conn.query("DELETE FROM spare_parts WHERE part_number LIKE 'TEST-P3C-%'");
    await conn.query("DELETE FROM service_types WHERE name LIKE 'TEST_P3C_%'");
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

    // Filler users guarantee advisorUserId !== advisorEmpId
    await insertUser('test_p3c_pad1', 'CUSTOMER');
    await insertUser('test_p3c_pad2', 'CUSTOMER');
    await insertUser('test_p3c_pad3', 'CUSTOMER');

    advisorUserId = await insertUser('test_p3c_adv', 'SERVICE_ADVISOR');
    const techUserId = await insertUser('test_p3c_tech', 'TECHNICIAN');
    const cust1UserId = await insertUser('test_p3c_cust1', 'CUSTOMER');
    const cust2UserId = await insertUser('test_p3c_cust2', 'CUSTOMER');

    const [advEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3C Advisor', 'SERVICE_ADVISOR', 'test_p3c_adv@test.local', 1)",
      [advisorUserId]
    );
    advisorEmpId = Number(advEmp.insertId);
    assert.notEqual(advisorUserId, advisorEmpId, 'Fixture must have user_id !== employee_id');

    const [tEmp] = await conn.query(
      "INSERT INTO employees (user_id, full_name, employee_role, email, is_active) VALUES (?, 'P3C Tech', 'TECHNICIAN', 'test_p3c_tech@test.local', 1)",
      [techUserId]
    );
    techEmpId = Number(tEmp.insertId);

    const [c1] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P3C Customer One', '01950000001', 'test_p3c_cust1@test.local', 1)",
      [cust1UserId]
    );
    cust1Id = Number(c1.insertId);

    const [c2] = await conn.query(
      "INSERT INTO customers (user_id, full_name, phone, email, is_active) VALUES (?, 'P3C Customer Two', '01950000002', 'test_p3c_cust2@test.local', 1)",
      [cust2UserId]
    );
    const cust2Id = Number(c2.insertId);

    const [v1] = await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP3C 101', 'Toyota', 'Corolla', 2022, 42000, 1)",
      [cust1Id]
    );
    veh1Id = Number(v1.insertId);

    await conn.query(
      "INSERT INTO vehicles (customer_id, plate_number, make, model, model_year, current_odometer_km, is_active) VALUES (?, 'TP3C 202', 'Honda', 'Civic', 2021, 51000, 1)",
      [cust2Id]
    );

    const [st1] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3C_SVC', 'Brake overhaul labor', 600.00, 1)"
    );
    svcTypeId = Number(st1.insertId);

    const [stZero] = await conn.query(
      "INSERT INTO service_types (name, description, standard_price, is_active) VALUES ('TEST_P3C_WARRANTY', 'Complimentary warranty check', 0.00, 1)"
    );
    svcTypeZeroId = Number(stZero.insertId);

    const [sp] = await conn.query(
      "INSERT INTO spare_parts (part_number, name, unit_price, quantity_in_stock, reorder_level, is_active) VALUES ('TEST-P3C-BELT', 'OEM Timing Belt', 520.00, 5, 1, 1)"
    );
    partId = Number(sp.insertId);

    const createCompletedOrder = async ({
      receivedAt,
      estimatedCost,
      finalCost,
      servicePrice,
      usePart,
      serviceType,
    }) => {
      const [o] = await conn.query(
        `INSERT INTO service_orders
           (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
            reported_problem, inspection_findings, diagnostic_notes, status,
            estimated_cost, estimate_approved, completed_at, final_cost)
         VALUES (?, ?, ?, ?, 42000, 'Customer reported brake noise',
                 'INTERNAL_FINDING_SECRET', 'INTERNAL_DIAG_SECRET',
                 'COMPLETED', ?, 1, CURRENT_TIMESTAMP, ?)`,
        [veh1Id, cust1Id, advisorEmpId, receivedAt, estimatedCost, finalCost]
      );
      const oid = Number(o.insertId);

      await conn.query(
        `INSERT INTO service_order_items
           (service_order_id, service_type_id, quantity, price_charged, labor_minutes, work_notes, work_status)
         VALUES (?, ?, 1.00, ?, 45, 'INTERNAL_WORK_NOTE_SECRET', 'DONE')`,
        [oid, serviceType, servicePrice]
      );

      await conn.query(
        `INSERT INTO work_logs (service_order_id, technician_id, activity_description)
         VALUES (?, ?, 'INTERNAL_WORK_LOG_SECRET')`,
        [oid, techEmpId]
      );

      if (usePart) {
        await conn.query(
          `INSERT INTO part_usage
             (service_order_id, part_id, requested_by, quantity_requested, quantity_used,
              unit_price_charged, status, notes)
           VALUES (?, ?, ?, 1, 1, 520.00, 'USED', 'INTERNAL_PART_NOTE_SECRET')`,
          [oid, partId, techEmpId]
        );
      }
      return oid;
    };

    // Order 1 (newest received_at so GET /customer/home returns it for cust1):
    // estimated_cost = 900.00 vs actual final_cost = 1120.00 (600 service + 520 part)
    orderPaidFlowId = await createCompletedOrder({
      receivedAt: '2026-12-12 18:00:00',
      estimatedCost: '900.00',
      finalCost: '1120.00',
      servicePrice: '600.00',
      usePart: true,
      serviceType: svcTypeId,
    });

    // Order 2: Zero-cost (0.00) warranty completed order
    orderZeroCostId = await createCompletedOrder({
      receivedAt: '2026-12-12 16:00:00',
      estimatedCost: '0.00',
      finalCost: '0.00',
      servicePrice: '0.00',
      usePart: false,
      serviceType: svcTypeZeroId,
    });

    // Order 3: PENDING order (must block invoice & delivery)
    const [op] = await conn.query(
      `INSERT INTO service_orders
         (vehicle_id, customer_id, advisor_id, received_at, odometer_in_km,
          reported_problem, status, estimated_cost)
       VALUES (?, ?, ?, '2026-12-12 14:00:00', 42000, 'Pending check', 'PENDING', 500.00)`,
      [veh1Id, cust1Id, advisorEmpId]
    );
    orderPendingId = Number(op.insertId);

    // Order 4: Completed with no invoice (tests INVOICE_REQUIRED on deliver & 403/404)
    orderNoInvoiceId = await createCompletedOrder({
      receivedAt: '2026-12-12 13:00:00',
      estimatedCost: '600.00',
      finalCost: '600.00',
      servicePrice: '600.00',
      usePart: false,
      serviceType: svcTypeId,
    });

    // Order 5: Completed with UNPAID invoice (tests Option A INVOICE_UNPAID on deliver)
    orderUnpaidBlockId = await createCompletedOrder({
      receivedAt: '2026-12-12 12:00:00',
      estimatedCost: '600.00',
      finalCost: '600.00',
      servicePrice: '600.00',
      usePart: false,
      serviceType: svcTypeId,
    });

    // Order 6: Completed for concurrent same-key payment test
    orderConcurrentPayId = await createCompletedOrder({
      receivedAt: '2026-12-12 11:00:00',
      estimatedCost: '600.00',
      finalCost: '600.00',
      servicePrice: '600.00',
      usePart: false,
      serviceType: svcTypeId,
    });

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

  advisorToken = await login('test_p3c_adv');
  techToken = await login('test_p3c_tech');
  cust1Token = await login('test_p3c_cust1');
  cust2Token = await login('test_p3c_cust2');
});

after(async () => {
  if (server) {
    await new Promise((resolve) => server.close(resolve));
  }
  await cleanupFixture();
  await pool.end();
});

describe('Phase 3C: Invoicing, Simulated Local Payment & Vehicle Handover (FR-13 & FR-14)', () => {
  it('enforces final_cost fidelity, rejects non-COMPLETED and non-zero discount, and handles concurrent invoice creation safely', async () => {
    // Non-COMPLETED rejected
    const badStatus = await req('POST', `/api/v1/service-orders/${orderPendingId}/invoice`, {
      token: advisorToken,
      body: {},
    });
    assert.equal(badStatus.status, 409);
    assert.equal(badStatus.data.code, 'ORDER_NOT_COMPLETED');

    // Safeguard 1: non-zero discount rejected
    const badDiscount = await req('POST', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {
      token: advisorToken,
      body: { discount: '50.00' },
    });
    assert.equal(badDiscount.status, 400);
    assert.equal(badDiscount.data.code, 'DISCOUNT_NOT_SUPPORTED');

    // Concurrent invoice generation creates exactly 1 row
    const [r1, r2] = await Promise.all([
      req('POST', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {
        token: advisorToken,
        body: { notes: 'ADVISOR_INTERNAL_INV_NOTE' },
      }),
      req('POST', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {
        token: advisorToken,
        body: { notes: 'ADVISOR_INTERNAL_INV_NOTE' },
      }),
    ]);

    const statuses = [r1.status, r2.status].sort();
    assert.deepEqual(statuses, [200, 201]);

    const inv = r1.data.invoice;
    assert.equal(inv.totalAmount, '1120.00'); // matches final_cost, NOT estimated_cost 900.00
    assert.equal(inv.servicesTotal, '600.00');
    assert.equal(inv.partsTotal, '520.00');
    assert.equal(inv.discount, '0.00');
    assert.equal(inv.paymentStatus, 'UNPAID');
    assert.equal(inv.paidAt, null);
    assert.equal(inv.amountPaid, '0.00');
    assert.equal(inv.remainingBalance, '1120.00');
    assert.equal(inv.noPaymentDue, false);

    // Verify exactly 1 DB row and estimated_cost untouched
    const [[counts]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM invoices WHERE service_order_id = ?',
      [orderPaidFlowId]
    );
    assert.equal(Number(counts.cnt), 1);

    const [[soRow]] = await pool.query(
      'SELECT estimated_cost, final_cost FROM service_orders WHERE service_order_id = ?',
      [orderPaidFlowId]
    );
    assert.equal(String(soRow.estimated_cost), '900.00');
    assert.equal(String(soRow.final_cost), '1120.00');
  });

  it('handles zero-cost (0.00) invoices with payment_status=PAID, paid_at=NULL, 0 payment rows, blocks payment with 409, and delivers cleanly', async () => {
    const gen = await req('POST', `/api/v1/service-orders/${orderZeroCostId}/invoice`, {
      token: advisorToken,
      body: {},
    });
    assert.equal(gen.status, 201);
    assert.equal(gen.data.invoice.totalAmount, '0.00');
    assert.equal(gen.data.invoice.paymentStatus, 'PAID');
    assert.equal(gen.data.invoice.paidAt, null);
    assert.equal(gen.data.invoice.noPaymentDue, true);

    // Verify directly in MySQL: payment_status='PAID', paid_at IS NULL, 0 payments rows
    const [[invDb]] = await pool.query(
      'SELECT invoice_id, payment_status, paid_at FROM invoices WHERE service_order_id = ?',
      [orderZeroCostId]
    );
    assert.equal(invDb.payment_status, 'PAID');
    assert.equal(invDb.paid_at, null);

    // Attempting payment against zero-cost invoice -> 409 INVOICE_ALREADY_PAID, 0 rows written
    const payAttempt = await req(
      'POST',
      `/api/v1/service-orders/${orderZeroCostId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'zero-cost-attempt-1' },
        body: { amount: '1.00', paymentMethod: 'CASH' },
      }
    );
    assert.equal(payAttempt.status, 409);
    assert.equal(payAttempt.data.code, 'INVOICE_ALREADY_PAID');

    const [[payCnt]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM payments WHERE invoice_id = ?',
      [invDb.invoice_id]
    );
    assert.equal(Number(payCnt.cnt), 0);

    // Deliver cleanly with 0 payments
    const deliv = await req('POST', `/api/v1/service-orders/${orderZeroCostId}/deliver`, {
      token: advisorToken,
      body: { receiverName: 'Warranty Owner' },
    });
    assert.equal(deliv.status, 200);
    assert.equal(deliv.data.status, 'DELIVERED');
    assert.equal(deliv.data.deliveredTo, 'Warranty Owner');

    const [[payCntAfter]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM payments WHERE invoice_id = ?',
      [invDb.invoice_id]
    );
    assert.equal(Number(payCntAfter.cnt), 0);
  });

  it('verifies trg_payment_after_insert, derived balances, overpayment rejection, per-invoice idempotency-first retries (even after PAID and DELIVERED), and conflicts', async () => {
    // Reject float, zero, negative
    const badFloat = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'bad-float' },
        body: { amount: 500, paymentMethod: 'CASH' },
      }
    );
    assert.equal(badFloat.status, 400);

    const badZero = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'bad-zero' },
        body: { amount: '0.00', paymentMethod: 'CASH' },
      }
    );
    assert.equal(badZero.status, 400);

    // Partial payment: 500.00 CASH
    const p1 = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-1' },
        body: { amount: '500.00', paymentMethod: 'CASH', notes: 'INTERNAL_PAY_NOTE_1' },
      }
    );
    assert.equal(p1.status, 201);
    assert.equal(p1.data.replayed, false);
    assert.equal(p1.data.invoice.paymentStatus, 'UNPAID');
    assert.equal(p1.data.invoice.paidAt, null);
    assert.equal(p1.data.invoice.amountPaid, '500.00');
    assert.equal(p1.data.invoice.remainingBalance, '620.00');

    // Verify idem: prefix stored in transaction_reference
    const [[payRow1]] = await pool.query(
      'SELECT transaction_reference FROM payments WHERE payment_id = ?',
      [p1.data.paymentId]
    );
    assert.equal(payRow1.transaction_reference, 'idem:pay-part-1');

    // Overpayment rejected (620.01 > 620.00)
    const over = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-over-1' },
        body: { amount: '620.01', paymentMethod: 'CARD' },
      }
    );
    assert.equal(over.status, 409);
    assert.equal(over.data.code, 'OVERPAYMENT_NOT_ALLOWED');

    // Remaining payment: 620.00 CARD -> trg_payment_after_insert flips invoice to PAID
    const p2 = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-2' },
        body: { amount: '620.00', paymentMethod: 'CARD', notes: 'INTERNAL_PAY_NOTE_2' },
      }
    );
    assert.equal(p2.status, 201);
    assert.equal(p2.data.invoice.paymentStatus, 'PAID');
    assert.ok(p2.data.invoice.paidAt, 'trg_payment_after_insert must populate paid_at');
    assert.equal(p2.data.invoice.amountPaid, '1120.00');
    assert.equal(p2.data.invoice.remainingBalance, '0.00');

    // Idempotency-first retry AFTER invoice is PAID: same key + same amount & method -> 200 original paymentId
    const replayAfterPaid = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-2' },
        body: { amount: '620.00', paymentMethod: 'CARD' },
      }
    );
    assert.equal(replayAfterPaid.status, 200);
    assert.equal(replayAfterPaid.data.replayed, true);
    assert.equal(replayAfterPaid.data.paymentId, p2.data.paymentId);

    // Same key + different amount -> 409 IDEMPOTENCY_KEY_MISMATCH
    const mismatchAmt = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-2' },
        body: { amount: '619.00', paymentMethod: 'CARD' },
      }
    );
    assert.equal(mismatchAmt.status, 409);
    assert.equal(mismatchAmt.data.code, 'IDEMPOTENCY_KEY_MISMATCH');

    // Same key + different method -> 409 IDEMPOTENCY_KEY_MISMATCH
    const mismatchMethod = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-2' },
        body: { amount: '620.00', paymentMethod: 'CASH' },
      }
    );
    assert.equal(mismatchMethod.status, 409);
    assert.equal(mismatchMethod.data.code, 'IDEMPOTENCY_KEY_MISMATCH');

    // Deliver order (concurrent same receiver -> 1 status_history row)
    const [d1, d2] = await Promise.all([
      req('POST', `/api/v1/service-orders/${orderPaidFlowId}/deliver`, {
        token: advisorToken,
        body: { receiverName: 'Ahmed Receiver' },
      }),
      req('POST', `/api/v1/service-orders/${orderPaidFlowId}/deliver`, {
        token: advisorToken,
        body: { receiverName: 'Ahmed Receiver' },
      }),
    ]);
    assert.equal(d1.status, 200);
    assert.equal(d2.status, 200);
    assert.equal(d1.data.status, 'DELIVERED');
    assert.equal(d1.data.deliveredTo, 'Ahmed Receiver');

    // Retry delivery with DIFFERENT receiverName -> 409 ORDER_ALREADY_DELIVERED
    const diffReceiver = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/deliver`,
      {
        token: advisorToken,
        body: { receiverName: 'Someone Else' },
      }
    );
    assert.equal(diffReceiver.status, 409);
    assert.equal(diffReceiver.data.code, 'ORDER_ALREADY_DELIVERED');

    // Idempotency-first retry AFTER order is DELIVERED -> still returns 200 original paymentId!
    const replayAfterDelivered = await req(
      'POST',
      `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`,
      {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'pay-part-2' },
        body: { amount: '620.00', paymentMethod: 'CARD' },
      }
    );
    assert.equal(replayAfterDelivered.status, 200);
    assert.equal(replayAfterDelivered.data.replayed, true);
    assert.equal(replayAfterDelivered.data.paymentId, p2.data.paymentId);

    // Verify exact counts + distinct user_id !== employee_id FK audit
    const [histRows] = await pool.query(
      "SELECT changed_by FROM status_history WHERE service_order_id = ? AND old_status = 'COMPLETED' AND new_status = 'DELIVERED'",
      [orderPaidFlowId]
    );
    assert.equal(histRows.length, 1);
    assert.equal(Number(histRows[0].changed_by), advisorUserId);
    assert.notEqual(Number(histRows[0].changed_by), advisorEmpId);

    const [auditRows] = await pool.query(
      "SELECT user_id FROM audit_logs WHERE entity_name = 'service_orders' AND entity_id = ? AND action = 'VEHICLE_DELIVERED'",
      [String(orderPaidFlowId)]
    );
    assert.equal(auditRows.length, 1);
    assert.equal(Number(auditRows[0].user_id), advisorUserId);

    const [[payTotalCnt]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM payments WHERE invoice_id = ?',
      [p2.data.invoice.invoiceId]
    );
    assert.equal(Number(payTotalCnt.cnt), 2);
  });

  it('enforces Option A delivery gating (INVOICE_REQUIRED, blank receiverName, INVOICE_UNPAID) and concurrent same-key payment deduplication', async () => {
    // Missing invoice -> 409 INVOICE_REQUIRED
    const noInv = await req('POST', `/api/v1/service-orders/${orderNoInvoiceId}/deliver`, {
      token: advisorToken,
      body: { receiverName: 'Test Receiver' },
    });
    assert.equal(noInv.status, 409);
    assert.equal(noInv.data.code, 'INVOICE_REQUIRED');

    // Blank receiverName -> 400
    const blankName = await req('POST', `/api/v1/service-orders/${orderNoInvoiceId}/deliver`, {
      token: advisorToken,
      body: { receiverName: '   ' },
    });
    assert.equal(blankName.status, 400);

    // Option A: UNPAID invoice -> 409 INVOICE_UNPAID
    const genUnpaid = await req('POST', `/api/v1/service-orders/${orderUnpaidBlockId}/invoice`, {
      token: advisorToken,
      body: {},
    });
    assert.equal(genUnpaid.status, 201);
    const unpaidDeliv = await req('POST', `/api/v1/service-orders/${orderUnpaidBlockId}/deliver`, {
      token: advisorToken,
      body: { receiverName: 'Early Receiver' },
    });
    assert.equal(unpaidDeliv.status, 409);
    assert.equal(unpaidDeliv.data.code, 'INVOICE_UNPAID');

    // Concurrent same-key payments create exactly 1 payments row
    const genConc = await req('POST', `/api/v1/service-orders/${orderConcurrentPayId}/invoice`, {
      token: advisorToken,
      body: {},
    });
    assert.equal(genConc.status, 201);

    const [cp1, cp2] = await Promise.all([
      req('POST', `/api/v1/service-orders/${orderConcurrentPayId}/invoice/payments`, {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'conc-pay-key-1' },
        body: { amount: '600.00', paymentMethod: 'BANK_TRANSFER' },
      }),
      req('POST', `/api/v1/service-orders/${orderConcurrentPayId}/invoice/payments`, {
        token: advisorToken,
        headers: { 'Idempotency-Key': 'conc-pay-key-1' },
        body: { amount: '600.00', paymentMethod: 'BANK_TRANSFER' },
      }),
    ]);
    assert.deepEqual([cp1.status, cp2.status].sort(), [200, 201]);
    assert.equal(cp1.data.paymentId, cp2.data.paymentId);

    const [[cpCnt]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM payments WHERE invoice_id = ?',
      [genConc.data.invoice.invoiceId]
    );
    assert.equal(Number(cpCnt.cnt), 1);
  });

  it('enforces RBAC, owner-only customer invoice access, Safeguard 2 DTO sanitization, and DELIVERED Customer Home visibility', async () => {
    // TECHNICIAN -> 403 on all Phase 3C endpoints
    for (const [m, p, b] of [
      ['POST', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {}],
      ['GET', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, undefined],
      ['POST', `/api/v1/service-orders/${orderPaidFlowId}/invoice/payments`, { amount: '10.00', paymentMethod: 'CASH' }],
      ['POST', `/api/v1/service-orders/${orderPaidFlowId}/deliver`, { receiverName: 'X' }],
    ]) {
      const r = await req(m, p, {
        token: techToken,
        headers: { 'Idempotency-Key': 'tech-forbid' },
        body: b,
      });
      assert.equal(r.status, 403, `TECHNICIAN must be 403 on ${m} ${p}`);
    }

    // Non-owning customer -> 403 on GET /invoice BOTH when invoice exists AND when it does not
    const nonOwnerWithInv = await req('GET', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {
      token: cust2Token,
    });
    assert.equal(nonOwnerWithInv.status, 403);

    const nonOwnerNoInv = await req('GET', `/api/v1/service-orders/${orderNoInvoiceId}/invoice`, {
      token: cust2Token,
    });
    assert.equal(nonOwnerNoInv.status, 403);

    // Owning customer cannot call advisor write endpoints -> 403
    const custWrite = await req('POST', `/api/v1/service-orders/${orderPaidFlowId}/deliver`, {
      token: cust1Token,
      body: { receiverName: 'Self' },
    });
    assert.equal(custWrite.status, 403);

    // Owning customer reads invoice -> 200 OK with Safeguard 2 strict sanitization
    const ownerInv = await req('GET', `/api/v1/service-orders/${orderPaidFlowId}/invoice`, {
      token: cust1Token,
    });
    assert.equal(ownerInv.status, 200);
    const inv = ownerInv.data.invoice;
    assert.equal(inv.totalAmount, '1120.00');
    assert.equal(inv.amountPaid, '1120.00');
    assert.equal(inv.remainingBalance, '0.00');
    assert.equal(inv.paymentStatus, 'PAID');
    assert.equal(inv.deliveredTo, 'Ahmed Receiver');

    // Safeguard 2: zero internal notes, transactionReference, or workshop fields
    assert.equal('notes' in inv, false, 'invoices.notes must be omitted for CUSTOMER');
    for (const p of inv.payments) {
      assert.equal('notes' in p, false, 'payments.notes must be omitted for CUSTOMER');
      assert.equal(
        'transactionReference' in p,
        false,
        'payments.transaction_reference must be omitted for CUSTOMER'
      );
    }
    for (const line of inv.lines) {
      assert.equal('itemId' in line, false);
      assert.equal('item_id' in line, false);
      assert.equal('partUsageId' in line, false);
      assert.equal('part_usage_id' in line, false);
      assert.equal('workNotes' in line, false);
      assert.equal('laborMinutes' in line, false);
    }
    const serialized = JSON.stringify(ownerInv.data);
    assert.equal(serialized.includes('INTERNAL_'), false, 'Zero internal secrets in customer invoice');
    assert.equal(serialized.includes('ADVISOR_INTERNAL_INV_NOTE'), false);
    assert.equal(serialized.includes('idem:'), false);

    // Owning customer's Customer Home still returns the DELIVERED order
    const home = await req('GET', '/api/v1/customer/home', { token: cust1Token });
    assert.equal(home.status, 200);
    assert.equal(home.data.activeOrder.serviceOrderId, orderPaidFlowId);
    assert.equal(home.data.activeOrder.status, 'DELIVERED');
  });
});
