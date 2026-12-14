const crypto = require('crypto');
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
 * Phase 2B Estimate Service (SRS FR-06 & FR-07 + DFD Level 0 Mapping):
 * - FR-06 (SA): Service Advisor adds catalogue services from `service_types`
 *   (synced into `service_order_items`) and estimated parts/materials.
 * - FR-07 (SA) + DFD Level 0 (Customer -> Price Approval / Rejection):
 *   Service Advisor prepares and publishes itemized price estimates (`PUT /estimate`),
 *   and ONLY the owning Customer submits Approve/Decline (`POST /estimate/decision`).
 *   TECHNICIAN is strictly forbidden (403) on all estimate endpoints.
 * - Price estimates are completely independent of pickup ETA (`estimated_completion`)
 *   and never transition `service_orders.status` out of `PENDING`.
 */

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

function buildCustomerSafeSummary(status, waitingPartName) {
  switch (status) {
    case 'PENDING':
      return 'Your vehicle is checked in and queued for service.';
    case 'IN_SERVICE':
      return 'A technician is actively working on your vehicle.';
    case 'WAITING_FOR_PARTS':
      return waitingPartName
        ? `Waiting on ${waitingPartName.toLowerCase()} (out of stock).`
        : 'Paused while waiting for a required replacement part.';
    case 'COMPLETED':
      return 'Service is complete and your vehicle is ready for pickup.';
    case 'DELIVERED':
      return 'Your vehicle has been delivered.';
    case 'CANCELLED':
      return 'This service order was cancelled before completion.';
    default:
      return 'Service order status updated.';
  }
}

function computeVersionHash({
  currency,
  customerNotes,
  servicesSubtotalCents,
  partsSubtotalCents,
  totalCents,
  items,
}) {
  const canonical = JSON.stringify({
    currency,
    customerNotes: customerNotes || null,
    servicesSubtotalCents: servicesSubtotalCents.toString(),
    partsSubtotalCents: partsSubtotalCents.toString(),
    totalCents: totalCents.toString(),
    items: items.map((item) => ({
      lineType: item.lineType,
      serviceTypeId: item.serviceTypeId,
      description: item.description,
      quantity: item.quantity,
      unitPriceCents: item.unitPriceCents.toString(),
      lineTotalCents: item.lineTotalCents.toString(),
    })),
  });
  return crypto.createHash('sha256').update(canonical).digest('hex');
}

/**
 * Strips internal database item identifiers (`serviceOrderItemId`, `item_id`) from
 * estimate line items so customer-facing responses never expose internal keys.
 */
function stripInternalItemIds(items) {
  return items.map((item) => {
    const { serviceOrderItemId, item_id, ...clean } = item;
    return clean;
  });
}

/**
 * Resolves missing `serviceOrderItemId` values on legacy `SERVICE` lines for the
 * latest editable (PENDING) quote of an order.
 *
 * Safeguards:
 * - Pre-seeds `claimedItemIds` with any `serviceOrderItemId` already present on `snapshotItems`
 *   so a legacy line can never claim a row already referenced by another line.
 * - Requires ONE exact match on the same order across:
 *   1. `service_type_id`
 *   2. exact `quantity` (scaled hundredths, BigInt)
 *   3. exact `price_charged` unit price (scaled cents, BigInt — never floats)
 * - If ANY legacy line has 0 matches (missing) or >1 matches / collision (ambiguous),
 *   returns `{ ok: false, ... }` WITHOUT attaching any partially hydrated IDs.
 */
function resolveLegacyServiceOrderItems(snapshotItems, serviceOrderItemRows) {
  const claimedItemIds = new Set();
  for (const item of snapshotItems) {
    if (
      item.lineType === 'SERVICE' &&
      item.serviceOrderItemId !== undefined &&
      item.serviceOrderItemId !== null
    ) {
      claimedItemIds.add(Number(item.serviceOrderItemId));
    }
  }

  const normalizedDbRows = (serviceOrderItemRows || []).map((row) => {
    const qtyRes = parseQuantityStringToHundredths(String(row.quantity));
    const priceRes = parseMoneyStringToCents(String(row.price_charged));
    return {
      itemId: Number(row.item_id),
      serviceTypeId: Number(row.service_type_id),
      qtyHundredths: qtyRes.ok ? qtyRes.hundredths : null,
      unitPriceCents: priceRes.ok ? priceRes.cents : null,
    };
  });

  const hydratedItems = [];
  const resolvedByServiceType = new Map();

  for (const item of snapshotItems) {
    if (
      item.lineType !== 'SERVICE' ||
      (item.serviceOrderItemId !== undefined && item.serviceOrderItemId !== null)
    ) {
      hydratedItems.push(item);
      continue;
    }

    const itemQtyRes = parseQuantityStringToHundredths(String(item.quantity));
    const itemUnitPriceCents =
      item.unitPriceCents !== undefined && item.unitPriceCents !== null
        ? BigInt(item.unitPriceCents)
        : (() => {
            const p = parseMoneyStringToCents(String(item.unitPrice));
            return p.ok ? p.cents : null;
          })();

    if (!itemQtyRes.ok || itemUnitPriceCents === null) {
      return {
        ok: false,
        code: 'LEGACY_ITEM_RESOLUTION_BLOCKED',
        reason:
          'This legacy estimate contains a service line that could not be matched to a unique order item.',
      };
    }

    const matches = normalizedDbRows.filter(
      (r) =>
        !claimedItemIds.has(r.itemId) &&
        r.serviceTypeId === Number(item.serviceTypeId) &&
        r.qtyHundredths === itemQtyRes.hundredths &&
        r.unitPriceCents === itemUnitPriceCents
    );

    if (matches.length !== 1) {
      return {
        ok: false,
        code: 'LEGACY_ITEM_RESOLUTION_BLOCKED',
        reason:
          matches.length === 0
            ? 'Cannot safely edit this legacy estimate because an existing service line has no exact matching order item.'
            : 'Cannot safely edit this legacy estimate because an existing service line matches multiple order items ambiguously.',
      };
    }

    const matchedId = matches[0].itemId;
    claimedItemIds.add(matchedId);
    resolvedByServiceType.set(Number(item.serviceTypeId), matchedId);
    hydratedItems.push({
      ...item,
      serviceOrderItemId: matchedId,
    });
  }

  return {
    ok: true,
    items: hydratedItems,
    resolvedByServiceType,
  };
}

function formatEstimateDto(revisionRow, decisionRows, options = {}) {
  if (!revisionRow) return null;
  const {
    includeInternalItemIds = false,
    overrideItems = null,
    editable = undefined,
    editBlockedCode = undefined,
    editBlockedReason = undefined,
  } = options;

  const parsedRaw =
    overrideItems ||
    (typeof revisionRow.items_snapshot === 'string'
      ? JSON.parse(revisionRow.items_snapshot)
      : revisionRow.items_snapshot);

  const items = includeInternalItemIds
    ? parsedRaw
    : stripInternalItemIds(parsedRaw);

  const decisions = decisionRows.map((d) => ({
    decisionId: Number(d.decision_id),
    revisionId: Number(d.revision_id),
    versionNumber: Number(d.version_number),
    decision: d.decision,
    decidedByRole: d.decided_by_role,
    decisionNote: d.decision_note || null,
    decidedAt: toIsoOrNull(d.decided_at),
  }));

  const currentDecision =
    decisions.find((d) => d.revisionId === Number(revisionRow.revision_id)) ||
    null;

  return {
    revisionId: Number(revisionRow.revision_id),
    versionNumber: Number(revisionRow.version_number),
    versionHash: revisionRow.version_hash,
    currency: revisionRow.currency,
    servicesSubtotalCents: Number(revisionRow.services_subtotal_cents),
    partsSubtotalCents: Number(revisionRow.parts_subtotal_cents),
    totalCents: Number(revisionRow.total_cents),
    servicesSubtotal: formatScaled2(revisionRow.services_subtotal_cents),
    partsSubtotal: formatScaled2(revisionRow.parts_subtotal_cents),
    total: formatScaled2(revisionRow.total_cents),
    customerNotes: revisionRow.customer_notes || null,
    items,
    createdAt: toIsoOrNull(revisionRow.created_at),
    currentDecision,
    decisionHistory: decisions,
    ...(editable !== undefined ? { editable } : {}),
    ...(editBlockedCode !== undefined ? { editBlockedCode } : {}),
    ...(editBlockedReason !== undefined ? { editBlockedReason } : {}),
  };
}

async function fetchLatestRevisionAndDecisions(conn, serviceOrderId) {
  const [revRows] = await conn.query(
    `SELECT revision_id, service_order_id, version_number, version_hash, currency,
            services_subtotal_cents, parts_subtotal_cents, total_cents,
            customer_notes, items_snapshot, created_by, created_at
       FROM estimate_revisions
      WHERE service_order_id = ?
      ORDER BY version_number DESC
      LIMIT 1`,
    [serviceOrderId]
  );

  if (revRows.length === 0) {
    return { latestRevision: null, decisions: [] };
  }

  const [decRows] = await conn.query(
    `SELECT decision_id, revision_id, version_number, decision,
            decided_by_user_id, decided_by_role, decision_note, decided_at
       FROM estimate_decisions
      WHERE service_order_id = ?
      ORDER BY decided_at DESC, decision_id DESC`,
    [serviceOrderId]
  );

  return { latestRevision: revRows[0], decisions: decRows };
}

async function getActiveServiceTypes() {
  const [rows] = await pool.query(
    `SELECT service_type_id, name, description, standard_price
       FROM service_types
      WHERE is_active = 1
      ORDER BY service_type_id ASC`
  );

  return {
    statusCode: 200,
    data: {
      currency: config.serviceCenterCurrency,
      serviceTypes: rows.map((r) => {
        const parsed = parseMoneyStringToCents(String(r.standard_price));
        const cents = parsed.ok ? Number(parsed.cents) : 0;
        return {
          serviceTypeId: Number(r.service_type_id),
          name: r.name,
          description: r.description || null,
          standardPriceCents: cents,
          standardPrice: formatScaled2(cents),
        };
      }),
    },
  };
}

/**
 * Returns customer-safe order details + latest estimate revision & decision history.
 * Enforces ownership BEFORE any status checks so non-owning customers always get 403.
 */
async function getServiceOrderDetailsForUser(serviceOrderId, user) {
  const conn = await pool.getConnection();
  try {
    const [orders] = await conn.query(
      `SELECT so.service_order_id, so.customer_id, so.status, so.received_at,
              so.estimated_completion, so.cancellation_reason,
              v.vehicle_id, v.plate_number, v.make, v.model, v.model_year,
              v.current_odometer_km
         FROM service_orders so
         JOIN vehicles v ON v.vehicle_id = so.vehicle_id
        WHERE so.service_order_id = ?
        LIMIT 1`,
      [serviceOrderId]
    );

    if (orders.length === 0) {
      return { statusCode: 404, error: 'Service order not found' };
    }
    const order = orders[0];

    // Ownership check FIRST (zero data leakage to other customers).
    if (user.role === 'CUSTOMER') {
      if (
        !user.customerId ||
        Number(order.customer_id) !== Number(user.customerId)
      ) {
        return { statusCode: 403, error: 'Access denied' };
      }
    } else if (user.role !== 'SERVICE_ADVISOR') {
      return { statusCode: 403, error: 'Access denied' };
    }

    let waitingPartName = null;
    if (order.status === 'WAITING_FOR_PARTS') {
      const [puRows] = await conn.query(
        `SELECT sp.name
           FROM part_usage pu
           JOIN spare_parts sp ON sp.part_id = pu.part_id
          WHERE pu.service_order_id = ? AND pu.status = 'UNAVAILABLE'
          ORDER BY pu.requested_at DESC
          LIMIT 1`,
        [serviceOrderId]
      );
      if (puRows.length > 0) waitingPartName = puRows[0].name;
    }

    const { latestRevision, decisions } = await fetchLatestRevisionAndDecisions(
      conn,
      serviceOrderId
    );

    let estimateDto = null;
    if (latestRevision) {
      if (user.role === 'CUSTOMER') {
        // Customer responses NEVER run legacy item hydration and NEVER expose internal item IDs.
        estimateDto = formatEstimateDto(latestRevision, decisions, {
          includeInternalItemIds: false,
        });
      } else if (order.status !== 'PENDING') {
        // Non-PENDING orders are read-only; never run legacy item hydration.
        estimateDto = formatEstimateDto(latestRevision, decisions, {
          includeInternalItemIds: false,
          editable: false,
          editBlockedCode: null,
          editBlockedReason: null,
        });
      } else {
        // SERVICE_ADVISOR on latest editable (PENDING) quote only.
        const rawSnapshot =
          typeof latestRevision.items_snapshot === 'string'
            ? JSON.parse(latestRevision.items_snapshot)
            : latestRevision.items_snapshot;
        const hasLegacyServiceLine = rawSnapshot.some(
          (item) =>
            item.lineType === 'SERVICE' &&
            (item.serviceOrderItemId === undefined ||
              item.serviceOrderItemId === null)
        );

        if (!hasLegacyServiceLine) {
          estimateDto = formatEstimateDto(latestRevision, decisions, {
            includeInternalItemIds: true,
            editable: true,
            editBlockedCode: null,
            editBlockedReason: null,
          });
        } else {
          const [orderItemRows] = await conn.query(
            `SELECT item_id, service_type_id, quantity, price_charged
               FROM service_order_items
              WHERE service_order_id = ?`,
            [serviceOrderId]
          );
          const resolution = resolveLegacyServiceOrderItems(
            rawSnapshot,
            orderItemRows
          );
          if (resolution.ok) {
            estimateDto = formatEstimateDto(latestRevision, decisions, {
              includeInternalItemIds: true,
              overrideItems: resolution.items,
              editable: true,
              editBlockedCode: null,
              editBlockedReason: null,
            });
          } else {
            // Safeguard 2: return blocked state WITHOUT attaching partially hydrated IDs.
            estimateDto = formatEstimateDto(latestRevision, decisions, {
              includeInternalItemIds: true,
              overrideItems: rawSnapshot,
              editable: false,
              editBlockedCode: resolution.code,
              editBlockedReason: resolution.reason,
            });
          }
        }
      }
    }

    return {
      statusCode: 200,
      data: {
        order: {
          serviceOrderId: Number(order.service_order_id),
          orderNumber: formatOrderNumber(
            order.service_order_id,
            order.received_at
          ),
          status: order.status,
          estimatedCompletion: toIsoOrNull(order.estimated_completion),
          statusSummary: buildCustomerSafeSummary(order.status, waitingPartName),
          waitingReasonLabel: waitingPartName
            ? `${waitingPartName} (out of stock)`
            : null,
          cancellationReason:
            order.status === 'CANCELLED'
              ? order.cancellation_reason || null
              : null,
          vehicle: {
            vehicleId: Number(order.vehicle_id),
            plateNumber: order.plate_number,
            make: order.make,
            model: order.model,
            modelYear: Number(order.model_year),
            currentOdometerKm: Number(order.current_odometer_km || 0),
          },
        },
        estimate: estimateDto,
      },
    };
  } finally {
    conn.release();
  }
}

/**
 * Service Advisor publishes a new itemized estimate revision on a PENDING order.
 * Enforces optimistic concurrency (`expectedVersionNumber` + `expectedVersionHash`)
 * under the same `service_orders FOR UPDATE` row lock used for customer decisions.
 */
async function publishEstimate(serviceOrderId, payload, user) {
  if (!user.employeeId) {
    return { statusCode: 403, error: 'Active service advisor profile required' };
  }

  // Validate optimistic concurrency base version marker.
  const rawExpVer = payload.expectedVersionNumber;
  const expectedVersionNumber =
    rawExpVer === null || rawExpVer === undefined ? 0 : Number(rawExpVer);
  if (!Number.isInteger(expectedVersionNumber) || expectedVersionNumber < 0) {
    return {
      statusCode: 400,
      error: 'expectedVersionNumber must be 0 (for first estimate) or a positive integer',
    };
  }
  const expectedVersionHash =
    payload.expectedVersionHash === null ||
    payload.expectedVersionHash === undefined ||
    payload.expectedVersionHash === ''
      ? null
      : String(payload.expectedVersionHash).trim();

  if (expectedVersionNumber === 0 && expectedVersionHash !== null) {
    return {
      statusCode: 400,
      error: 'expectedVersionHash must be null when expectedVersionNumber is 0',
    };
  }
  if (
    expectedVersionNumber > 0 &&
    (!expectedVersionHash || !/^[a-f0-9]{64}$/i.test(expectedVersionHash))
  ) {
    return {
      statusCode: 400,
      error: 'Valid expectedVersionHash is required when revising an existing estimate',
    };
  }

  if (!Array.isArray(payload.items) || payload.items.length === 0) {
    return { statusCode: 400, error: 'At least one estimate line item is required' };
  }
  if (payload.items.length > 50) {
    return { statusCode: 400, error: 'Too many estimate line items (max 50)' };
  }

  const customerNotes =
    payload.customerNotes !== undefined &&
    payload.customerNotes !== null &&
    String(payload.customerNotes).trim().length > 0
      ? String(payload.customerNotes).trim()
      : null;
  if (customerNotes && customerNotes.length > 500) {
    return { statusCode: 400, error: 'customerNotes exceeds 500 characters' };
  }

  // Pre-validate items with exact fixed-precision decimal-string math.
  const parsedItems = [];
  const seenServiceTypeIds = new Set();
  const seenServiceOrderItemIds = new Set();

  for (let i = 0; i < payload.items.length; i++) {
    const raw = payload.items[i] || {};
    const lineType = String(raw.lineType || '').trim().toUpperCase();
    if (lineType !== 'SERVICE' && lineType !== 'PART') {
      return {
        statusCode: 400,
        error: `Item #${i + 1}: lineType must be SERVICE or PART`,
      };
    }

    let serviceTypeId = null;
    let serviceOrderItemId = null;
    let description = String(raw.description || '').trim();
    if (lineType === 'SERVICE') {
      serviceTypeId = Number(raw.serviceTypeId);
      if (!Number.isInteger(serviceTypeId) || serviceTypeId <= 0) {
        return {
          statusCode: 400,
          error: `Item #${i + 1}: valid serviceTypeId is required for SERVICE lines`,
        };
      }
      if (seenServiceTypeIds.has(serviceTypeId)) {
        return {
          statusCode: 400,
          code: 'DUPLICATE_SERVICE_LINE',
          error: `Duplicate catalogue service line (serviceTypeId=${serviceTypeId}) is not supported`,
        };
      }
      seenServiceTypeIds.add(serviceTypeId);

      if (
        raw.serviceOrderItemId !== undefined &&
        raw.serviceOrderItemId !== null &&
        raw.serviceOrderItemId !== ''
      ) {
        serviceOrderItemId = Number(raw.serviceOrderItemId);
        if (!Number.isInteger(serviceOrderItemId) || serviceOrderItemId <= 0) {
          return {
            statusCode: 400,
            error: `Item #${i + 1}: serviceOrderItemId must be a positive integer`,
          };
        }
        if (seenServiceOrderItemIds.has(serviceOrderItemId)) {
          return {
            statusCode: 400,
            error: `Item #${i + 1}: duplicate serviceOrderItemId (${serviceOrderItemId})`,
          };
        }
        seenServiceOrderItemIds.add(serviceOrderItemId);
      }
    } else {
      if (description.length === 0 || description.length > 200) {
        return {
          statusCode: 400,
          error: `Item #${i + 1}: description (1-200 chars) is required for PART lines`,
        };
      }
    }

    const qtyRes = parseQuantityStringToHundredths(raw.quantity);
    if (!qtyRes.ok) {
      return { statusCode: 400, error: `Item #${i + 1}: ${qtyRes.error}` };
    }

    const priceRes = parseMoneyStringToCents(raw.unitPrice);
    if (!priceRes.ok) {
      return { statusCode: 400, error: `Item #${i + 1}: ${priceRes.error}` };
    }

    const lineTotalRes = computeLineTotalCents(qtyRes.hundredths, priceRes.cents);
    if (!lineTotalRes.ok) {
      return { statusCode: 400, error: `Item #${i + 1}: ${lineTotalRes.error}` };
    }

    parsedItems.push({
      lineType,
      serviceTypeId,
      serviceOrderItemId,
      description,
      qtyHundredths: qtyRes.hundredths,
      quantity: formatScaled2(qtyRes.hundredths),
      unitPriceCents: priceRes.cents,
      unitPrice: formatScaled2(priceRes.cents),
      lineTotalCents: lineTotalRes.cents,
      lineTotal: formatScaled2(lineTotalRes.cents),
    });
  }

  let servicesSubtotalCents = 0n;
  let partsSubtotalCents = 0n;
  for (const item of parsedItems) {
    if (item.lineType === 'SERVICE') {
      servicesSubtotalCents += item.lineTotalCents;
    } else {
      partsSubtotalCents += item.lineTotalCents;
    }
  }
  const totalCents = servicesSubtotalCents + partsSubtotalCents;
  if (totalCents > MAX_MONEY_CENTS) {
    return {
      statusCode: 400,
      error: 'Estimate grand total exceeds DECIMAL(12,2) limit (9999999999.99)',
    };
  }

  const currency = config.serviceCenterCurrency;
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock the service_orders row FOR UPDATE (same lock used by customer decisions).
    const [orderRows] = await conn.query(
      `SELECT service_order_id, status
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    if (orderRows[0].status !== 'PENDING') {
      await conn.rollback();
      return {
        statusCode: 409,
        error: `Estimates can only be created or edited while order is PENDING (current: ${orderRows[0].status})`,
      };
    }

    // 2. Verify optimistic concurrency base version under the order lock.
    const { latestRevision } = await fetchLatestRevisionAndDecisions(
      conn,
      serviceOrderId
    );
    const currentVersionNumber = latestRevision
      ? Number(latestRevision.version_number)
      : 0;
    const currentVersionHash = latestRevision
      ? latestRevision.version_hash
      : null;

    if (
      expectedVersionNumber !== currentVersionNumber ||
      (expectedVersionNumber > 0 && expectedVersionHash !== currentVersionHash)
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'STALE_ESTIMATE',
        error:
          'This estimate was updated since you opened it. Reload the latest estimate before saving.',
      };
    }

    // 3. Validate all SERVICE line serviceTypeIds against active catalogue.
    const serviceTypeIds = [
      ...new Set(
        parsedItems
          .filter((it) => it.lineType === 'SERVICE')
          .map((it) => it.serviceTypeId)
      ),
    ];
    const serviceNameById = new Map();
    if (serviceTypeIds.length > 0) {
      const [stRows] = await conn.query(
        'SELECT service_type_id, name FROM service_types WHERE is_active = 1 AND service_type_id IN (?)',
        [serviceTypeIds]
      );
      for (const r of stRows) {
        serviceNameById.set(Number(r.service_type_id), r.name);
      }
      for (const id of serviceTypeIds) {
        if (!serviceNameById.has(id)) {
          await conn.rollback();
          return {
            statusCode: 400,
            error: `Active service type ${id} not found in catalogue`,
          };
        }
      }
    }

    // 4. Safe reconciliation of `service_order_items` (Pre-Phase-2C + Phase 2C follow-up):
    //    Lock existing rows FOR UPDATE, recheck legacy snapshot resolution & drift under
    //    the lock, enforce worked-item immutability (serviceTypeId, quantity, unitPrice,
    //    and removal), and validate EVERYTHING before any DB write so rejected edits
    //    produce zero partial writes.
    const [existingItemRows] = await conn.query(
      `SELECT item_id, service_type_id, quantity, price_charged,
              labor_minutes, work_notes, work_status
         FROM service_order_items
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );

    // 4a. Lock-time recheck & drift protection for legacy snapshots lacking serviceOrderItemId.
    if (latestRevision) {
      const latestSnapshotItems =
        typeof latestRevision.items_snapshot === 'string'
          ? JSON.parse(latestRevision.items_snapshot)
          : latestRevision.items_snapshot;
      const hasLegacyServiceLine = latestSnapshotItems.some(
        (item) =>
          item.lineType === 'SERVICE' &&
          (item.serviceOrderItemId === undefined ||
            item.serviceOrderItemId === null)
      );

      if (hasLegacyServiceLine) {
        const lockResolution = resolveLegacyServiceOrderItems(
          latestSnapshotItems,
          existingItemRows
        );
        if (!lockResolution.ok) {
          await conn.rollback();
          return {
            statusCode: 409,
            code: lockResolution.code,
            error: lockResolution.reason,
          };
        }

        // Safeguard 3: verify submitted serviceOrderItemId values match lock-time resolved rows
        // (never silently remap a stale ID if a different row became the exact match between read & save).
        for (const item of parsedItems) {
          if (item.lineType !== 'SERVICE') continue;
          if (lockResolution.resolvedByServiceType.has(item.serviceTypeId)) {
            const expectedLockItemId = lockResolution.resolvedByServiceType.get(
              item.serviceTypeId
            );
            if (item.serviceOrderItemId !== expectedLockItemId) {
              await conn.rollback();
              return {
                statusCode: 409,
                code: 'LEGACY_ITEM_RESOLUTION_BLOCKED',
                error:
                  'Underlying order items changed since this legacy estimate was loaded. Reload before saving.',
              };
            }
          }
        }
      }
    }

    const isWorkedItem = (row) =>
      row.work_status !== 'PLANNED' ||
      row.labor_minutes !== null ||
      (row.work_notes !== null && String(row.work_notes).trim().length > 0);

    const existingById = new Map();
    const existingByServiceType = new Map();
    for (const row of existingItemRows) {
      const id = Number(row.item_id);
      const stId = Number(row.service_type_id);
      existingById.set(id, row);
      if (!existingByServiceType.has(stId)) {
        existingByServiceType.set(stId, []);
      }
      existingByServiceType.get(stId).push(row);
    }

    const matchedExistingIds = new Set();
    const unchangedWorkedIds = new Set();
    for (const item of parsedItems) {
      if (item.lineType !== 'SERVICE') continue;
      if (item.serviceOrderItemId !== null) {
        const existing = existingById.get(item.serviceOrderItemId);
        if (!existing) {
          await conn.rollback();
          return {
            statusCode: 400,
            code: 'INVALID_SERVICE_LINE_ID',
            error: `serviceOrderItemId ${item.serviceOrderItemId} does not belong to this service order`,
          };
        }
        if (isWorkedItem(existing)) {
          const existingQtyRes = parseQuantityStringToHundredths(
            String(existing.quantity)
          );
          const existingPriceRes = parseMoneyStringToCents(
            String(existing.price_charged)
          );
          const typeChanged =
            Number(existing.service_type_id) !== item.serviceTypeId;
          const qtyChanged =
            !existingQtyRes.ok || existingQtyRes.hundredths !== item.qtyHundredths;
          const priceChanged =
            !existingPriceRes.ok || existingPriceRes.cents !== item.unitPriceCents;

          if (typeChanged || qtyChanged || priceChanged) {
            await conn.rollback();
            return {
              statusCode: 409,
              code: 'WORKED_ITEM_PROTECTED',
              error: `Cannot modify service item ${item.serviceOrderItemId} (service type, quantity, or unit price) because work has already been recorded on it.`,
            };
          }
          unchangedWorkedIds.add(item.serviceOrderItemId);
        }
        matchedExistingIds.add(item.serviceOrderItemId);
      } else if (existingByServiceType.has(item.serviceTypeId)) {
        // Strict Option A: never silently match on serviceTypeId alone.
        await conn.rollback();
        return {
          statusCode: 409,
          code: 'MISSING_SERVICE_LINE_ID',
          error: `Existing service line (serviceTypeId=${item.serviceTypeId}) must include its stable serviceOrderItemId when revising an estimate.`,
        };
      }
    }

    // Protect any existing worked item that the incoming payload attempts to remove.
    const removableUnworkedIds = [];
    for (const row of existingItemRows) {
      const id = Number(row.item_id);
      if (!matchedExistingIds.has(id)) {
        if (isWorkedItem(row)) {
          await conn.rollback();
          return {
            statusCode: 409,
            code: 'WORKED_ITEM_PROTECTED',
            error: `Cannot remove service item ${id} because work has already been recorded on it.`,
          };
        }
        removableUnworkedIds.push(id);
      }
    }

    // Apply safe reconciliation writes to `service_order_items`.
    if (removableUnworkedIds.length > 0) {
      await conn.query(
        'DELETE FROM service_order_items WHERE service_order_id = ? AND item_id IN (?)',
        [serviceOrderId, removableUnworkedIds]
      );
    }

    for (const item of parsedItems) {
      if (item.lineType !== 'SERVICE') continue;
      if (item.serviceOrderItemId !== null) {
        // Skip UPDATE for unchanged worked rows so they remain completely untouched.
        if (unchangedWorkedIds.has(item.serviceOrderItemId)) {
          continue;
        }
        await conn.query(
          `UPDATE service_order_items
              SET service_type_id = ?,
                  quantity = ?,
                  price_charged = ?
            WHERE item_id = ? AND service_order_id = ?`,
          [
            item.serviceTypeId,
            item.quantity,
            item.unitPrice,
            item.serviceOrderItemId,
            serviceOrderId,
          ]
        );
      } else {
        const [insItem] = await conn.query(
          `INSERT INTO service_order_items
            (service_order_id, service_type_id, quantity, price_charged, work_status)
           VALUES (?, ?, ?, ?, 'PLANNED')`,
          [serviceOrderId, item.serviceTypeId, item.quantity, item.unitPrice]
        );
        item.serviceOrderItemId = Number(insItem.insertId);
      }
    }

    // Canonical snapshot items (using catalogue service name + stable serviceOrderItemId).
    const snapshotItems = parsedItems.map((item) => ({
      lineType: item.lineType,
      serviceTypeId: item.serviceTypeId,
      ...(item.lineType === 'SERVICE'
        ? { serviceOrderItemId: item.serviceOrderItemId }
        : {}),
      description:
        item.lineType === 'SERVICE'
          ? serviceNameById.get(item.serviceTypeId)
          : item.description,
      quantity: item.quantity,
      unitPriceCents: Number(item.unitPriceCents),
      unitPrice: item.unitPrice,
      lineTotalCents: Number(item.lineTotalCents),
      lineTotal: item.lineTotal,
    }));

    const nextVersionNumber = currentVersionNumber + 1;
    const versionHash = computeVersionHash({
      currency,
      customerNotes,
      servicesSubtotalCents,
      partsSubtotalCents,
      totalCents,
      items: snapshotItems,
    });

    // 5. Insert new immutable estimate_revisions snapshot (prior revisions & decisions untouched).
    const [revRes] = await conn.query(
      `INSERT INTO estimate_revisions
        (service_order_id, version_number, version_hash, currency,
         services_subtotal_cents, parts_subtotal_cents, total_cents,
         customer_notes, items_snapshot, created_by)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        serviceOrderId,
        nextVersionNumber,
        versionHash,
        currency,
        servicesSubtotalCents.toString(),
        partsSubtotalCents.toString(),
        totalCents.toString(),
        customerNotes,
        JSON.stringify(snapshotItems),
        user.userId,
      ]
    );
    const newRevisionId = Number(revRes.insertId);

    // 6. Update `service_orders.estimated_cost` and reset `estimate_approved = NULL`
    //    (requires fresh customer review). Never touch `status` or `estimated_completion`.
    await conn.query(
      `UPDATE service_orders
          SET estimated_cost = ?,
              estimate_approved = NULL,
              estimate_decided_at = NULL
        WHERE service_order_id = ?`,
      [formatScaled2(totalCents), serviceOrderId]
    );

    // 7. Audit log entry.
    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ESTIMATE_PUBLISHED', 'estimate_revisions', ?, ?)`,
      [
        user.userId,
        String(newRevisionId),
        JSON.stringify({
          serviceOrderId,
          versionNumber: nextVersionNumber,
          versionHash,
          totalCents: Number(totalCents),
          currency,
        }),
      ]
    );

    const { latestRevision: savedRev, decisions } =
      await fetchLatestRevisionAndDecisions(conn, serviceOrderId);
    await conn.commit();

    return {
      statusCode: 200,
      data: {
        estimate: formatEstimateDto(savedRev, decisions, {
          includeInternalItemIds: true,
          editable: true,
          editBlockedCode: null,
          editBlockedReason: null,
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
 * Owning CUSTOMER submits Approve or Decline bound to the exact estimate revision
 * (`versionNumber` + `versionHash`) they reviewed.
 * Enforces ownership BEFORE status checks so non-owning customers always get 403.
 */
async function submitCustomerEstimateDecision(serviceOrderId, payload, user) {
  if (!user.customerId) {
    return { statusCode: 403, error: 'Access denied' };
  }

  const decision = String(payload.decision || '').trim().toUpperCase();
  if (decision !== 'APPROVED' && decision !== 'DECLINED') {
    return { statusCode: 400, error: 'decision must be APPROVED or DECLINED' };
  }

  const versionNumber = Number(payload.versionNumber);
  if (!Number.isInteger(versionNumber) || versionNumber <= 0) {
    return { statusCode: 400, error: 'Valid positive versionNumber is required' };
  }

  const versionHash = String(payload.versionHash || '').trim();
  if (!/^[a-f0-9]{64}$/i.test(versionHash)) {
    return { statusCode: 400, error: 'Valid versionHash is required' };
  }

  const decisionNote =
    payload.decisionNote !== undefined &&
    payload.decisionNote !== null &&
    String(payload.decisionNote).trim().length > 0
      ? String(payload.decisionNote).trim()
      : null;
  if (decisionNote && decisionNote.length > 500) {
    return { statusCode: 400, error: 'decisionNote exceeds 500 characters' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // 1. Lock the service_orders row FOR UPDATE.
    const [orderRows] = await conn.query(
      `SELECT service_order_id, customer_id, status
         FROM service_orders
        WHERE service_order_id = ?
        FOR UPDATE`,
      [serviceOrderId]
    );
    if (orderRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Service order not found' };
    }
    const order = orderRows[0];

    // 2. Ownership check BEFORE order-status check (403 without leaking order state).
    if (Number(order.customer_id) !== Number(user.customerId)) {
      await conn.rollback();
      return { statusCode: 403, error: 'Access denied' };
    }

    // 3. Order must be PENDING to accept a decision.
    if (order.status !== 'PENDING') {
      await conn.rollback();
      return {
        statusCode: 409,
        error: `Estimate decisions are only allowed while order is PENDING (current: ${order.status})`,
      };
    }

    // 4. Verify latest revision matches exact versionNumber + versionHash.
    const { latestRevision, decisions } = await fetchLatestRevisionAndDecisions(
      conn,
      serviceOrderId
    );
    if (!latestRevision) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'NO_ESTIMATE',
        error: 'No price estimate has been prepared for this order yet.',
      };
    }
    if (
      Number(latestRevision.version_number) !== versionNumber ||
      latestRevision.version_hash !== versionHash
    ) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'STALE_ESTIMATE',
        error:
          'The estimate has been updated. Please reload the latest estimate before deciding.',
      };
    }

    // 5. Reject duplicate decision on the same revision.
    const alreadyDecided = decisions.some(
      (d) => Number(d.revision_id) === Number(latestRevision.revision_id)
    );
    if (alreadyDecided) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'ALREADY_DECIDED',
        error: 'A decision has already been recorded for this estimate revision.',
      };
    }

    // 6. Insert immutable `estimate_decisions` record bound via composite FK (service_order_id, revision_id).
    const [decRes] = await conn.query(
      `INSERT INTO estimate_decisions
        (service_order_id, revision_id, version_number, decision,
         decided_by_user_id, decided_by_role, decision_note)
       VALUES (?, ?, ?, ?, ?, 'CUSTOMER', ?)`,
      [
        serviceOrderId,
        latestRevision.revision_id,
        latestRevision.version_number,
        decision,
        user.userId,
        decisionNote,
      ]
    );
    const decisionId = Number(decRes.insertId);

    // 7. Update `service_orders.estimate_approved` & `estimate_decided_at`.
    //    Never touch `status` (remains PENDING) or `estimated_completion`.
    await conn.query(
      `UPDATE service_orders
          SET estimate_approved = ?,
              estimate_decided_at = CURRENT_TIMESTAMP
        WHERE service_order_id = ?`,
      [decision === 'APPROVED' ? 1 : 0, serviceOrderId]
    );

    // 8. Audit log entry.
    await conn.query(
      `INSERT INTO audit_logs
        (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ESTIMATE_DECIDED', 'estimate_decisions', ?, ?)`,
      [
        user.userId,
        String(decisionId),
        JSON.stringify({
          serviceOrderId,
          revisionId: Number(latestRevision.revision_id),
          versionNumber: Number(latestRevision.version_number),
          decision,
        }),
      ]
    );

    const refreshed = await fetchLatestRevisionAndDecisions(conn, serviceOrderId);
    await conn.commit();

    return {
      statusCode: 200,
      data: {
        estimate: formatEstimateDto(
          refreshed.latestRevision,
          refreshed.decisions,
          { includeInternalItemIds: false }
        ),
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
  getActiveServiceTypes,
  getServiceOrderDetailsForUser,
  publishEstimate,
  submitCustomerEstimateDecision,
};
