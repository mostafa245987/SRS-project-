const pool = require('../db/pool');
const config = require('../config/env');
const {
  MAX_MONEY_CENTS,
  parseMoneyStringToCents,
  parseQuantityStringToHundredths,
  computeLineTotalCents,
  formatScaled2,
} = require('../utils/money');

/**
 * Phase 3C Invoicing, Simulated Local Payment & Vehicle Handover Service (SRS FR-13 & FR-14).
 *
 * SRS Unpaid Delivery Policy Nuance (Option A — Approved):
 * - SRS FR-14 (Table 1), Table 3 (`Completed -> Delivered`), and `sp_change_service_order_status`
 *   require an invoice and receiver name (`delivered_to`) without checking `payment_status`.
 * - However, SRS Figure 28 (Invoice and Delivery Sequence Diagram) includes payment verification
 *   prior to vehicle handover.
 * - Phase 3C enforces Option A: `COMPLETED -> DELIVERED` requires BOTH `invoices.payment_status === 'PAID'`
 *   AND derived `remainingBalance === 0n` (rejecting unpaid delivery with `409 INVOICE_UNPAID`),
 *   while allowing zero-cost (`0.00`) invoices (issued directly with `payment_status = 'PAID'` and
 *   `paid_at = NULL`, 0 rows in `payments`) to hand over cleanly.
 *
 * Trigger Alignment:
 * - Never manually UPDATE `invoices.payment_status` or `invoices.paid_at` when recording a payment.
 *   MySQL's `trg_payment_after_insert` owns those two columns; we re-read `invoices` and completed
 *   `payments` inside the same transaction under `FOR UPDATE` locks before returning.
 *
 * Lock Order (deadlock-free across all Phase 3C writes):
 *   `service_orders ... FOR UPDATE` -> `invoices ... FOR UPDATE`
 */

const VALID_PAYMENT_METHODS = new Set(['CASH', 'CARD', 'WALLET', 'BANK_TRANSFER']);
const IDEM_PREFIX = 'idem:';
const MAX_IDEM_KEY_RAW_LEN = 95; // 'idem:' (5) + 95 = 100 (payments.transaction_reference VARCHAR(100))

function toIsoOrNull(val) {
  if (!val) return null;
  const d = val instanceof Date ? val : new Date(val);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function formatOrderNumber(serviceOrderId, receivedAt) {
  const year = receivedAt
    ? new Date(receivedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `SO-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

function formatInvoiceNumber(serviceOrderId, issuedAt) {
  const year = issuedAt
    ? new Date(issuedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `INV-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

function parsePositiveIntId(raw) {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : null;
}

/**
 * Computes exact `services_total`, `parts_total`, and line breakdowns from completed
 * non-CANCELLED `service_order_items` and `USED` `part_usage` rows using exact BigInt
 * ten-thousandths (`10^-4`) summation with single final rounding.
 */
async function loadActualInvoiceBreakdown(conn, serviceOrderId) {
  const [svcRows] = await conn.query(
    `SELECT soi.item_id, soi.service_type_id, st.name AS service_name,
            soi.quantity, soi.price_charged, soi.work_status
       FROM service_order_items soi
       JOIN service_types st ON st.service_type_id = soi.service_type_id
      WHERE soi.service_order_id = ?
        AND soi.work_status <> 'CANCELLED'
      ORDER BY soi.item_id ASC`,
    [serviceOrderId]
  );

  const [partRows] = await conn.query(
    `SELECT pu.part_usage_id, pu.part_id, sp.part_number, sp.name AS part_name,
            pu.quantity_used, pu.unit_price_charged, pu.status
       FROM part_usage pu
       JOIN spare_parts sp ON sp.part_id = pu.part_id
      WHERE pu.service_order_id = ?
        AND pu.status = 'USED'
      ORDER BY pu.part_usage_id ASC`,
    [serviceOrderId]
  );

  let servicesTenThousandths = 0n;
  const serviceLines = [];
  for (const row of svcRows) {
    const qtyRes = parseQuantityStringToHundredths(String(row.quantity));
    const priceRes = parseMoneyStringToCents(String(row.price_charged));
    if (!qtyRes.ok || !priceRes.ok) {
      throw new Error(`Invalid numeric data on service_order_items.item_id=${row.item_id}`);
    }
    servicesTenThousandths += qtyRes.hundredths * priceRes.cents;
    const lineRes = computeLineTotalCents(qtyRes.hundredths, priceRes.cents);
    if (!lineRes.ok) {
      throw new Error(lineRes.error);
    }
    serviceLines.push({
      lineType: 'SERVICE',
      description: row.service_name,
      quantity: formatScaled2(qtyRes.hundredths),
      unitPrice: formatScaled2(priceRes.cents),
      lineTotal: formatScaled2(lineRes.cents),
    });
  }

  let partsCents = 0n;
  const partLines = [];
  for (const row of partRows) {
    const qtyUsed = BigInt(row.quantity_used);
    const priceRes = parseMoneyStringToCents(String(row.unit_price_charged));
    if (!priceRes.ok) {
      throw new Error(`Invalid unit_price_charged on part_usage.part_usage_id=${row.part_usage_id}`);
    }
    const lineCents = qtyUsed * priceRes.cents;
    partsCents += lineCents;
    partLines.push({
      lineType: 'PART',
      description: row.part_name,
      partNumber: row.part_number,
      quantity: String(row.quantity_used),
      unitPrice: formatScaled2(priceRes.cents),
      lineTotal: formatScaled2(lineCents),
    });
  }

  const servicesCents = (servicesTenThousandths + 50n) / 100n;
  const totalCents = servicesCents + partsCents;

  return {
    servicesCents,
    partsCents,
    totalCents,
    lines: [...serviceLines, ...partLines],
  };
}

/**
 * Derives `amountPaidCents` and `remainingBalanceCents` from `payments WHERE payment_status = 'COMPLETED'`.
 * `invoices` has no stored `amount_paid` column in `Car_Maintenance_Center_Final.sql`.
 */
async function loadPaymentsAndBalances(conn, invoiceRow) {
  const [paymentRows] = await conn.query(
    `SELECT payment_id, invoice_id, amount, payment_method, payment_status,
            transaction_reference, payment_date, notes
       FROM payments
      WHERE invoice_id = ?
      ORDER BY payment_id ASC`,
    [invoiceRow.invoice_id]
  );

  const totalRes = parseMoneyStringToCents(String(invoiceRow.total_amount));
  const totalCents = totalRes.ok ? totalRes.cents : 0n;

  let amountPaidCents = 0n;
  for (const p of paymentRows) {
    if (p.payment_status === 'COMPLETED') {
      const amtRes = parseMoneyStringToCents(String(p.amount));
      if (amtRes.ok) {
        amountPaidCents += amtRes.cents;
      }
    }
  }

  const remainingBalanceCents =
    totalCents > amountPaidCents ? totalCents - amountPaidCents : 0n;

  return {
    paymentRows,
    totalCents,
    amountPaidCents,
    remainingBalanceCents,
  };
}

function buildInvoiceDto({
  orderRow,
  invoiceRow,
  breakdown,
  paymentRows,
  totalCents,
  amountPaidCents,
  remainingBalanceCents,
  role,
}) {
  const isCustomer = role === 'CUSTOMER';
  const currency = config.serviceCenterCurrency || 'EGP';
  const isZeroCost = totalCents === 0n;

  // Safeguard 2: For CUSTOMER, omit `invoices.notes`, `payments.notes`, and
  // `payments.transaction_reference` (internal retry key), as well as any internal
  // workshop fields or item IDs.
  const sanitizedPayments = paymentRows.map((p) => {
    const base = {
      paymentId: Number(p.payment_id),
      amount: formatScaled2(parseMoneyStringToCents(String(p.amount)).cents),
      paymentMethod: p.payment_method,
      paymentStatus: p.payment_status,
      paymentDate: toIsoOrNull(p.payment_date),
    };
    if (!isCustomer) {
      base.transactionReference = p.transaction_reference || null;
      base.notes = p.notes || null;
    }
    return base;
  });

  const dto = {
    invoiceId: Number(invoiceRow.invoice_id),
    invoiceNumber: invoiceRow.invoice_number,
    serviceOrderId: Number(orderRow.service_order_id),
    orderNumber: formatOrderNumber(orderRow.service_order_id, orderRow.received_at),
    orderStatus: orderRow.status,
    currency,
    issuedAt: toIsoOrNull(invoiceRow.issued_at),
    servicesTotal: formatScaled2(parseMoneyStringToCents(String(invoiceRow.services_total)).cents),
    partsTotal: formatScaled2(parseMoneyStringToCents(String(invoiceRow.parts_total)).cents),
    discount: formatScaled2(parseMoneyStringToCents(String(invoiceRow.discount)).cents),
    totalAmount: formatScaled2(totalCents),
    amountPaid: formatScaled2(amountPaidCents),
    remainingBalance: formatScaled2(remainingBalanceCents),
    paymentStatus: invoiceRow.payment_status,
    paidAt: toIsoOrNull(invoiceRow.paid_at),
    noPaymentDue: isZeroCost,
    deliveredAt: toIsoOrNull(orderRow.delivered_at),
    deliveredTo: orderRow.delivered_to || null,
    lines: breakdown.lines,
    payments: sanitizedPayments,
  };

  if (!isCustomer) {
    dto.notes = invoiceRow.notes || null;
  }

  return dto;
}

/**
 * POST /api/v1/service-orders/:id/invoice
 * Role: SERVICE_ADVISOR only (checked in route middleware before order lookup).
 * - Creates at most 1 invoice per COMPLETED order from persisted `service_orders.final_cost`.
 * - Fixed `0.00` discount in Phase 3C (Safeguard 1: rejects any non-zero discount with 400).
 * - Zero-cost (`0.00`) invoices are issued directly as `PAID` with `paid_at = NULL` (0 payment rows).
 * - Idempotent on retry/concurrency: if invoice already exists for this order, returns 200 OK.
 */
async function generateInvoice({ serviceOrderId, actorUser, body }) {
  const orderId = parsePositiveIntId(serviceOrderId);
  if (!orderId) {
    return { statusCode: 400, error: 'Invalid service order id' };
  }

  // Safeguard 1: Fixed 0.00 discount in Phase 3C; reject any non-zero or malformed discount
  if (body && body.discount !== undefined && body.discount !== null) {
    const discRes = parseMoneyStringToCents(String(body.discount));
    if (!discRes.ok || discRes.cents !== 0n) {
      return {
        statusCode: 400,
        code: 'DISCOUNT_NOT_SUPPORTED',
        error: 'Non-zero discounts are not supported in Phase 3C; discount must be 0.00',
      };
    }
  }

  let notes = null;
  if (body && body.notes !== undefined && body.notes !== null) {
    if (typeof body.notes !== 'string') {
      return { statusCode: 400, error: 'notes must be a string' };
    }
    const trimmed = body.notes.trim();
    if (trimmed.length > 500) {
      return { statusCode: 400, error: 'notes cannot exceed 500 characters' };
    }
    notes = trimmed.length > 0 ? trimmed : null;
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Lock service_orders FIRST
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status, received_at, final_cost, estimated_cost,
              delivered_at, delivered_to
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const orderRow = orderRows[0];

    // Check for existing invoice first (idempotent retry / concurrency safe)
    const [existingInvRows] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );

    if (existingInvRows.length > 0) {
      const existingInv = existingInvRows[0];
      const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
      const balances = await loadPaymentsAndBalances(conn, existingInv);
      await conn.commit();
      return {
        statusCode: 200,
        data: {
          created: false,
          invoice: buildInvoiceDto({
            orderRow,
            invoiceRow: existingInv,
            breakdown,
            ...balances,
            role: actorUser.role,
          }),
        },
      };
    }

    // Must be COMPLETED with persisted final_cost
    if (orderRow.status !== 'COMPLETED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_COMPLETED',
        error: `Cannot generate invoice while order status is ${orderRow.status}; order must be COMPLETED`,
      };
    }

    if (orderRow.final_cost === null || orderRow.final_cost === undefined) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'FINAL_COST_MISSING',
        error: 'Completed service order is missing persisted final_cost',
      };
    }

    const finalCostRes = parseMoneyStringToCents(String(orderRow.final_cost));
    if (!finalCostRes.ok) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'FINAL_COST_INVALID',
        error: 'Persisted final_cost is invalid',
      };
    }
    const finalCostCents = finalCostRes.cents;

    const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
    if (breakdown.totalCents !== finalCostCents) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'FINAL_COST_MISMATCH',
        error: 'Actual completed services and used parts total does not match persisted final_cost',
      };
    }
    if (finalCostCents > MAX_MONEY_CENTS) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVOICE_OVERFLOW',
        error: 'Invoice total exceeds DECIMAL(12,2) limit',
      };
    }

    const invoiceNumber = formatInvoiceNumber(orderId, new Date());
    const isZeroCost = finalCostCents === 0n;
    // Zero-cost invoice: issued directly as PAID with paid_at = NULL (no money changed hands)
    const initialPaymentStatus = isZeroCost ? 'PAID' : 'UNPAID';

    const [insRes] = await conn.query(
      `INSERT INTO invoices
         (invoice_number, service_order_id, services_total, parts_total, discount,
          total_amount, payment_status, paid_at, notes)
       VALUES (?, ?, ?, ?, '0.00', ?, ?, NULL, ?)`,
      [
        invoiceNumber,
        orderId,
        formatScaled2(breakdown.servicesCents),
        formatScaled2(breakdown.partsCents),
        formatScaled2(finalCostCents),
        initialPaymentStatus,
        notes,
      ]
    );
    const invoiceId = Number(insRes.insertId);

    const [[createdInv]] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE invoice_id = ?`,
      [invoiceId]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'INVOICE_CREATED', 'invoices', ?, ?)`,
      [
        actorUser.userId,
        String(invoiceId),
        JSON.stringify({
          serviceOrderId: orderId,
          invoiceNumber,
          servicesTotal: formatScaled2(breakdown.servicesCents),
          partsTotal: formatScaled2(breakdown.partsCents),
          discount: '0.00',
          totalAmount: formatScaled2(finalCostCents),
          paymentStatus: initialPaymentStatus,
        }),
      ]
    );

    const balances = await loadPaymentsAndBalances(conn, createdInv);
    await conn.commit();

    return {
      statusCode: 201,
      data: {
        created: true,
        invoice: buildInvoiceDto({
          orderRow,
          invoiceRow: createdInv,
          breakdown,
          ...balances,
          role: actorUser.role,
        }),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * GET /api/v1/service-orders/:id/invoice
 * Roles: SERVICE_ADVISOR or owning CUSTOMER (TECHNICIAN -> 403 in middleware).
 * - For CUSTOMER, enforces record ownership BEFORE checking whether an invoice exists (403 on mismatch).
 * - Sanitizes customer response (Safeguard 2).
 */
async function getInvoiceForOrder({ serviceOrderId, actorUser }) {
  const orderId = parsePositiveIntId(serviceOrderId);
  if (!orderId) {
    return { statusCode: 400, error: 'Invalid service order id' };
  }

  const conn = await pool.getConnection();
  try {
    const [orderRows] = await conn.query(
      `SELECT so.service_order_id, so.customer_id, so.status, so.received_at,
              so.final_cost, so.delivered_at, so.delivered_to, c.user_id AS customer_user_id
         FROM service_orders so
         JOIN customers c ON c.customer_id = so.customer_id
        WHERE so.service_order_id = ?
        LIMIT 1`,
      [orderId]
    );

    if (actorUser.role === 'CUSTOMER') {
      if (
        orderRows.length === 0 ||
        Number(orderRows[0].customer_user_id) !== Number(actorUser.userId)
      ) {
        return {
          statusCode: 403,
          error: 'Forbidden: you do not have access to this service order invoice',
        };
      }
    } else if (orderRows.length === 0) {
      return { statusCode: 404, error: 'Service order not found' };
    }

    const orderRow = orderRows[0];

    const [invRows] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE service_order_id = ?
        LIMIT 1`,
      [orderId]
    );

    if (invRows.length === 0) {
      return {
        statusCode: 404,
        code: 'INVOICE_NOT_FOUND',
        error: 'No invoice has been generated for this service order yet',
      };
    }

    const invoiceRow = invRows[0];
    const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
    const balances = await loadPaymentsAndBalances(conn, invoiceRow);

    return {
      statusCode: 200,
      data: {
        invoice: buildInvoiceDto({
          orderRow,
          invoiceRow,
          breakdown,
          ...balances,
          role: actorUser.role,
        }),
      },
    };
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/invoice/payments
 * Role: SERVICE_ADVISOR only.
 * - Simulated local workshop payment (no external gateway).
 * - Per-invoice Idempotency-Key stored in `payments.transaction_reference` with `idem:` prefix.
 * - Checks per-invoice idempotency FIRST under `service_orders -> invoices FOR UPDATE` locks,
 *   BEFORE rejecting already-paid invoices or already-delivered orders.
 * - Never manually updates `invoices.payment_status` or `invoices.paid_at`; lets
 *   `trg_payment_after_insert` update them and re-reads under the lock.
 */
async function recordSimulatedPayment({
  serviceOrderId,
  actorUser,
  idempotencyKeyHeader,
  body,
}) {
  const orderId = parsePositiveIntId(serviceOrderId);
  if (!orderId) {
    return { statusCode: 400, error: 'Invalid service order id' };
  }

  // Validate Idempotency-Key header
  if (typeof idempotencyKeyHeader !== 'string') {
    return {
      statusCode: 400,
      code: 'IDEMPOTENCY_KEY_REQUIRED',
      error: 'Idempotency-Key header is required',
    };
  }
  const trimmedKey = idempotencyKeyHeader.trim();
  if (trimmedKey.length === 0 || trimmedKey.length > MAX_IDEM_KEY_RAW_LEN) {
    return {
      statusCode: 400,
      code: 'IDEMPOTENCY_KEY_INVALID',
      error: `Idempotency-Key must be 1..${MAX_IDEM_KEY_RAW_LEN} characters`,
    };
  }
  const storedRef = `${IDEM_PREFIX}${trimmedKey}`;

  // Validate amount (exact positive decimal string — never JS float)
  if (!body || typeof body.amount !== 'string') {
    return {
      statusCode: 400,
      error: 'amount must be an exact positive decimal string (e.g. "1120.00")',
    };
  }
  const amountRes = parseMoneyStringToCents(body.amount);
  if (!amountRes.ok || amountRes.cents <= 0n) {
    return {
      statusCode: 400,
      error: 'amount must be a positive decimal string greater than 0.00',
    };
  }
  const amountCents = amountRes.cents;

  // Validate paymentMethod enum
  const paymentMethod =
    typeof body.paymentMethod === 'string'
      ? body.paymentMethod.trim().toUpperCase()
      : '';
  if (!VALID_PAYMENT_METHODS.has(paymentMethod)) {
    return {
      statusCode: 400,
      error: 'paymentMethod must be one of CASH, CARD, WALLET, BANK_TRANSFER',
    };
  }

  let notes = null;
  if (body.notes !== undefined && body.notes !== null) {
    if (typeof body.notes !== 'string') {
      return { statusCode: 400, error: 'notes must be a string' };
    }
    const trimmedNotes = body.notes.trim();
    if (trimmedNotes.length > 500) {
      return { statusCode: 400, error: 'notes cannot exceed 500 characters' };
    }
    notes = trimmedNotes.length > 0 ? trimmedNotes : null;
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Lock service_orders FIRST, then invoices
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status, received_at, final_cost,
              delivered_at, delivered_to
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const orderRow = orderRows[0];

    const [invRows] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );
    if (invRows.length === 0) {
      await conn.rollback();
      return {
        statusCode: 404,
        code: 'INVOICE_NOT_FOUND',
        error: 'No invoice exists for this service order',
      };
    }
    const invoiceRow = invRows[0];

    // 1. Per-invoice Idempotency-Key check FIRST (before PAID / DELIVERED rejections)
    const [existingPayRows] = await conn.query(
      `SELECT payment_id, amount, payment_method, payment_status, payment_date
         FROM payments
        WHERE invoice_id = ?
          AND transaction_reference = ?
        LIMIT 1`,
      [invoiceRow.invoice_id, storedRef]
    );

    if (existingPayRows.length > 0) {
      const existingPay = existingPayRows[0];
      const existingCents = parseMoneyStringToCents(String(existingPay.amount)).cents;
      if (
        existingCents !== amountCents ||
        existingPay.payment_method !== paymentMethod
      ) {
        await conn.rollback();
        return {
          statusCode: 409,
          code: 'IDEMPOTENCY_KEY_MISMATCH',
          error:
            'This Idempotency-Key was already used on this invoice with a different amount or payment method',
        };
      }

      const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
      const balances = await loadPaymentsAndBalances(conn, invoiceRow);
      await conn.commit();
      return {
        statusCode: 200,
        data: {
          replayed: true,
          paymentId: Number(existingPay.payment_id),
          invoice: buildInvoiceDto({
            orderRow,
            invoiceRow,
            breakdown,
            ...balances,
            role: actorUser.role,
          }),
        },
      };
    }

    // 2. New payment key: enforce order & invoice eligibility
    if (orderRow.status !== 'COMPLETED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_COMPLETED',
        error: `Cannot record payment while order status is ${orderRow.status}; order must be COMPLETED`,
      };
    }

    const currentBalances = await loadPaymentsAndBalances(conn, invoiceRow);
    if (
      invoiceRow.payment_status === 'PAID' ||
      currentBalances.remainingBalanceCents === 0n
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVOICE_ALREADY_PAID',
        error: 'This invoice is already settled with no remaining balance',
      };
    }

    if (amountCents > currentBalances.remainingBalanceCents) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'OVERPAYMENT_NOT_ALLOWED',
        error: `Payment amount (${formatScaled2(amountCents)}) exceeds remaining balance (${formatScaled2(currentBalances.remainingBalanceCents)})`,
      };
    }

    // 3. Insert into payments; let `trg_payment_after_insert` update `invoices.payment_status` and `paid_at`
    const [payIns] = await conn.query(
      `INSERT INTO payments
         (invoice_id, amount, payment_method, payment_status, transaction_reference, notes)
       VALUES (?, ?, ?, 'COMPLETED', ?, ?)`,
      [
        invoiceRow.invoice_id,
        formatScaled2(amountCents),
        paymentMethod,
        storedRef,
        notes,
      ]
    );
    const paymentId = Number(payIns.insertId);

    // 4. Re-read `invoices` after trigger execution under the same transaction lock
    const [[updatedInv]] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE invoice_id = ?`,
      [invoiceRow.invoice_id]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'PAYMENT_RECORDED', 'payments', ?, ?)`,
      [
        actorUser.userId,
        String(paymentId),
        JSON.stringify({
          serviceOrderId: orderId,
          invoiceId: Number(invoiceRow.invoice_id),
          amount: formatScaled2(amountCents),
          paymentMethod,
          simulatedLocal: true,
          invoicePaymentStatusAfter: updatedInv.payment_status,
        }),
      ]
    );

    const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
    const updatedBalances = await loadPaymentsAndBalances(conn, updatedInv);
    await conn.commit();

    return {
      statusCode: 201,
      data: {
        replayed: false,
        paymentId,
        invoice: buildInvoiceDto({
          orderRow,
          invoiceRow: updatedInv,
          breakdown,
          ...updatedBalances,
          role: actorUser.role,
        }),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * POST /api/v1/service-orders/:id/deliver
 * Role: SERVICE_ADVISOR only.
 * - Executes `COMPLETED -> DELIVERED` in a single app-owned transaction (does NOT call
 *   `sp_change_service_order_status` to avoid implicit commits).
 * - Enforces Option A: requires invoice exists AND `invoices.payment_status === 'PAID'`
 *   AND derived `remainingBalance === 0n` (zero-cost 0.00 invoices pass cleanly with 0 payment rows).
 * - Retry-safe: same trimmed `receiverName` on already-DELIVERED order returns 200 OK with 0 extra
 *   `status_history` rows; different `receiverName` on already-DELIVERED returns `409 ORDER_ALREADY_DELIVERED`.
 */
async function deliverServiceOrder({ serviceOrderId, actorUser, body }) {
  const orderId = parsePositiveIntId(serviceOrderId);
  if (!orderId) {
    return { statusCode: 400, error: 'Invalid service order id' };
  }

  if (!body || typeof body.receiverName !== 'string') {
    return {
      statusCode: 400,
      code: 'RECEIVER_NAME_REQUIRED',
      error: 'receiverName is required',
    };
  }
  const receiverName = body.receiverName.trim();
  if (receiverName.length === 0 || receiverName.length > 100) {
    return {
      statusCode: 400,
      code: 'RECEIVER_NAME_INVALID',
      error: 'receiverName must be a non-empty string up to 100 characters',
    };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Lock service_orders FIRST
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status, received_at, final_cost,
              delivered_at, delivered_to
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const orderRow = orderRows[0];

    // Lock invoice row if present
    const [invRows] = await conn.query(
      `SELECT invoice_id, invoice_number, service_order_id, issued_at,
              services_total, parts_total, discount, total_amount,
              payment_status, paid_at, notes
         FROM invoices
        WHERE service_order_id = ?
        FOR UPDATE`,
      [orderId]
    );

    // Handle already-DELIVERED orders cleanly (Safeguard 3)
    if (orderRow.status === 'DELIVERED') {
      if ((orderRow.delivered_to || '').trim() === receiverName) {
        const invoiceRow = invRows[0] || null;
        let invoiceDto = null;
        if (invoiceRow) {
          const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
          const balances = await loadPaymentsAndBalances(conn, invoiceRow);
          invoiceDto = buildInvoiceDto({
            orderRow,
            invoiceRow,
            breakdown,
            ...balances,
            role: actorUser.role,
          });
        }
        await conn.commit();
        return {
          statusCode: 200,
          data: {
            replayed: true,
            serviceOrderId: orderId,
            orderNumber: formatOrderNumber(orderId, orderRow.received_at),
            status: 'DELIVERED',
            deliveredAt: toIsoOrNull(orderRow.delivered_at),
            deliveredTo: orderRow.delivered_to,
            invoice: invoiceDto,
          },
        };
      }
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_ALREADY_DELIVERED',
        error: 'Service order has already been delivered to a different receiver',
      };
    }

    if (orderRow.status !== 'COMPLETED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ORDER_NOT_COMPLETED',
        error: `Cannot deliver order while status is ${orderRow.status}; order must be COMPLETED`,
      };
    }

    if (invRows.length === 0) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVOICE_REQUIRED',
        error: 'An invoice must be generated before delivering the vehicle',
      };
    }
    const invoiceRow = invRows[0];

    // Option A: require invoice settled (PAID + derived remainingBalance === 0n)
    const balances = await loadPaymentsAndBalances(conn, invoiceRow);
    if (
      invoiceRow.payment_status !== 'PAID' ||
      balances.remainingBalanceCents !== 0n
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INVOICE_UNPAID',
        error: `Invoice must be fully paid before vehicle handover (remaining balance: ${formatScaled2(balances.remainingBalanceCents)} ${config.serviceCenterCurrency || 'EGP'})`,
      };
    }

    // Transition COMPLETED -> DELIVERED + record handover fields
    await conn.query(
      `UPDATE service_orders
          SET status = 'DELIVERED',
              delivered_at = CURRENT_TIMESTAMP,
              delivered_to = ?
        WHERE service_order_id = ?`,
      [receiverName, orderId]
    );

    // Write exactly 1 status_history row (changed_by -> users.user_id)
    await conn.query(
      `INSERT INTO status_history
         (service_order_id, old_status, new_status, changed_by, changed_at, reason)
       VALUES (?, 'COMPLETED', 'DELIVERED', ?, CURRENT_TIMESTAMP, ?)`,
      [orderId, actorUser.userId, `Vehicle handed over to ${receiverName}`]
    );

    const [[updatedOrder]] = await conn.query(
      `SELECT service_order_id, status, received_at, final_cost,
              delivered_at, delivered_to
         FROM service_orders
        WHERE service_order_id = ?`,
      [orderId]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'VEHICLE_DELIVERED', 'service_orders', ?, ?)`,
      [
        actorUser.userId,
        String(orderId),
        JSON.stringify({
          invoiceId: Number(invoiceRow.invoice_id),
          invoiceNumber: invoiceRow.invoice_number,
          deliveredTo: receiverName,
          deliveredAt: toIsoOrNull(updatedOrder.delivered_at),
        }),
      ]
    );

    const breakdown = await loadActualInvoiceBreakdown(conn, orderId);
    await conn.commit();

    return {
      statusCode: 200,
      data: {
        replayed: false,
        serviceOrderId: orderId,
        orderNumber: formatOrderNumber(orderId, updatedOrder.received_at),
        status: updatedOrder.status,
        deliveredAt: toIsoOrNull(updatedOrder.delivered_at),
        deliveredTo: updatedOrder.delivered_to,
        invoice: buildInvoiceDto({
          orderRow: updatedOrder,
          invoiceRow,
          breakdown,
          ...balances,
          role: actorUser.role,
        }),
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

module.exports = {
  generateInvoice,
  getInvoiceForOrder,
  recordSimulatedPayment,
  deliverServiceOrder,
};
