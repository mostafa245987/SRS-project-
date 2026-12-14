const crypto = require('crypto');
const pool = require('../db/pool');
const config = require('../config/env');
const { hashPassword } = require('./authService');
const {
  parseMoneyStringToCents,
  parseQuantityStringToHundredths,
  computeLineTotalCents,
  formatScaled2,
} = require('../utils/money');

/**
 * Checkpoint 1 Service — Customer Journey (SRS FR-01, FR-02, FR-03, FR-04, FR-15).
 *
 * Security & Domain Guarantees:
 * - No shared default passwords and no automatic account linking by phone/email.
 * - Advisor-initiated single-use, high-entropy activation tokens (24h expiry);
 *   ONLY SHA-256(token) is stored in `customer_activation_tokens`. Never logged
 *   to console or `audit_logs`. Consumed in the same transaction that creates
 *   the owner's `users` row (salted scrypt) and links `customers.user_id`.
 * - Soft deactivation preserves all past orders/invoices (NFR-05) while blocking
 *   deactivated customer login (`users.is_active = 0`) and new intake (`409`).
 * - Canonicalized plate & VIN uniqueness (`409 DUPLICATE_PLATE` / `409 DUPLICATE_VIN`).
 * - Appointment check-in locks `appointments ... FOR UPDATE` so at most 1 `PENDING`
 *   service order can ever be created per appointment even under concurrency.
 * - Owner-only customer vehicle & history views (`403`-before-`404`) with strict
 *   customer DTO sanitization (zero internal workshop notes, logs, labor, or `idem:` keys).
 */

const TZ_ISO_REGEX =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?(?:Z|[+-]\d{2}:\d{2})$/;

function toIsoOrNull(val) {
  if (!val) return null;
  const d = val instanceof Date ? val : new Date(val);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function parseExplicitTzToMysqlUtc(raw) {
  if (typeof raw !== 'string' || !TZ_ISO_REGEX.test(raw.trim())) {
    return {
      ok: false,
      error: 'Datetime must be ISO-8601 with an explicit timezone (Z or ±HH:MM)',
    };
  }
  const d = new Date(raw.trim());
  if (Number.isNaN(d.getTime())) {
    return { ok: false, error: 'Invalid datetime value' };
  }
  const pad = (n) => String(n).padStart(2, '0');
  const mysqlUtc = `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(
    d.getUTCDate()
  )} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(
    d.getUTCSeconds()
  )}`;
  return { ok: true, mysqlUtc };
}

function parsePositiveIntId(raw) {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : null;
}

function formatOrderNumber(serviceOrderId, receivedAt) {
  const year = receivedAt
    ? new Date(receivedAt).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `SO-${year}-${String(serviceOrderId).padStart(4, '0')}`;
}

function formatAppointmentNumber(appointmentId, requestedDatetime) {
  const year = requestedDatetime
    ? new Date(requestedDatetime).getUTCFullYear()
    : new Date().getUTCFullYear();
  return `APT-${year}-${String(appointmentId).padStart(4, '0')}`;
}

function canonicalizePlate(raw) {
  if (typeof raw !== 'string') return '';
  return raw.trim().toUpperCase().replace(/\s+/g, ' ');
}

function plateCompareKey(raw) {
  return canonicalizePlate(raw).replace(/[\s-]+/g, '');
}

function canonicalizeVin(raw) {
  if (raw === undefined || raw === null) return null;
  if (typeof raw !== 'string') return '';
  const cleaned = raw.trim().toUpperCase().replace(/\s+/g, '');
  return cleaned.length > 0 ? cleaned : null;
}

function sha256Hex(raw) {
  return crypto.createHash('sha256').update(raw).digest('hex');
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-01: Customer Management & Authorized Owner Login Provisioning
// ─────────────────────────────────────────────────────────────────────────────

async function searchCustomers({ query = '', includeInactive = true }) {
  const trimmed = typeof query === 'string' ? query.trim() : '';
  const params = [];
  let where = 'WHERE 1=1';
  if (!includeInactive) {
    where += ' AND c.is_active = 1';
  }
  if (trimmed.length > 0) {
    const like = `%${trimmed}%`;
    where += ` AND (c.full_name LIKE ? OR c.phone LIKE ? OR c.email LIKE ?
      OR EXISTS (SELECT 1 FROM vehicles v WHERE v.customer_id=c.customer_id AND v.plate_number LIKE ?)
      OR EXISTS (SELECT 1 FROM service_orders so WHERE so.customer_id=c.customer_id AND so.service_order_id=?))`;
    params.push(like, like, like, like, /^\d+$/.test(trimmed) ? trimmed : 0);
  }

  const [customers] = await pool.query(
    `SELECT c.customer_id, c.user_id, c.full_name, c.phone, c.email, c.address,
            c.is_active, c.created_at, u.username
       FROM customers c
       LEFT JOIN users u ON u.user_id = c.user_id
      ${where}
      ORDER BY c.customer_id DESC
      LIMIT 100`,
    params
  );

  const custIds = customers.map((c) => Number(c.customer_id));
  const vehiclesByCustomer = new Map();
  if (custIds.length > 0) {
    const [vehRows] = await pool.query(
      `SELECT vehicle_id, customer_id, plate_number, vin, make, model,
              model_year, current_odometer_km, is_active
         FROM vehicles
        WHERE customer_id IN (?)
        ORDER BY vehicle_id ASC`,
      [custIds]
    );
    for (const v of vehRows) {
      const cid = Number(v.customer_id);
      if (!vehiclesByCustomer.has(cid)) vehiclesByCustomer.set(cid, []);
      vehiclesByCustomer.get(cid).push({
        vehicleId: Number(v.vehicle_id),
        plateNumber: v.plate_number,
        vin: v.vin || null,
        make: v.make,
        model: v.model,
        modelYear: Number(v.model_year),
        currentOdometerKm: Number(v.current_odometer_km || 0),
        isActive: Boolean(v.is_active),
      });
    }
  }

  return {
    statusCode: 200,
    data: {
      customers: customers.map((c) => ({
        customerId: Number(c.customer_id),
        fullName: c.full_name,
        phone: c.phone,
        email: c.email || null,
        address: c.address || null,
        isActive: Boolean(c.is_active),
        hasLogin: c.user_id !== null && c.user_id !== undefined,
        username: c.username || null,
        createdAt: toIsoOrNull(c.created_at),
        vehicles: vehiclesByCustomer.get(Number(c.customer_id)) || [],
      })),
    },
  };
}

async function createCustomer({ actorUser, body }) {
  const fullName =
    body && typeof body.fullName === 'string' ? body.fullName.trim() : '';
  const phone =
    body && typeof body.phone === 'string' ? body.phone.trim() : '';
  const email =
    body && typeof body.email === 'string' && body.email.trim().length > 0
      ? body.email.trim().toLowerCase()
      : null;
  const address =
    body && typeof body.address === 'string' && body.address.trim().length > 0
      ? body.address.trim()
      : null;

  if (!fullName || fullName.length > 100) {
    return { statusCode: 400, error: 'fullName is required (1..100 characters)' };
  }
  if (!phone || phone.length > 20) {
    return { statusCode: 400, error: 'phone is required (1..20 characters)' };
  }
  if (email && email.length > 150) {
    return { statusCode: 400, error: 'email cannot exceed 150 characters' };
  }
  if (address && address.length > 255) {
    return { statusCode: 400, error: 'address cannot exceed 255 characters' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Never auto-link to any existing user by phone or email.
    if (email) {
      const [dupEmail] = await conn.query(
        'SELECT customer_id FROM customers WHERE LOWER(email) = ? LIMIT 1',
        [email]
      );
      if (dupEmail.length > 0) {
        await conn.rollback();
        return {
          statusCode: 409,
          code: 'DUPLICATE_EMAIL',
          error: 'A customer with this email already exists',
        };
      }
    }

    const [ins] = await conn.query(
      `INSERT INTO customers (user_id, full_name, phone, email, address, is_active)
       VALUES (NULL, ?, ?, ?, ?, 1)`,
      [fullName, phone, email, address]
    );
    const customerId = Number(ins.insertId);

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'CUSTOMER_CREATED', 'customers', ?, ?)`,
      [
        actorUser.userId,
        String(customerId),
        JSON.stringify({ fullName, phone, email }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 201,
      data: {
        customer: {
          customerId,
          fullName,
          phone,
          email,
          address,
          isActive: true,
          hasLogin: false,
          username: null,
          vehicles: [],
        },
      },
    };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      return {
        statusCode: 409,
        code: 'DUPLICATE_EMAIL',
        error: 'A customer with this email already exists',
      };
    }
    throw err;
  } finally {
    conn.release();
  }
}

async function updateCustomer({ customerId: rawId, actorUser, body }) {
  const customerId = parsePositiveIntId(rawId);
  if (!customerId) {
    return { statusCode: 400, error: 'Invalid customerId' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [rows] = await conn.query(
      `SELECT customer_id, user_id, full_name, phone, email, address, is_active
         FROM customers
        WHERE customer_id = ?
        FOR UPDATE`,
      [customerId]
    );
    if (rows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Customer not found' };
    }
    const existing = rows[0];

    const fullName =
      body && Object.hasOwn(body, 'fullName')
        ? String(body.fullName || '').trim()
        : existing.full_name;
    const phone =
      body && Object.hasOwn(body, 'phone')
        ? String(body.phone || '').trim()
        : existing.phone;
    const email =
      body && Object.hasOwn(body, 'email')
        ? body.email && String(body.email).trim().length > 0
          ? String(body.email).trim().toLowerCase()
          : null
        : existing.email;
    const address =
      body && Object.hasOwn(body, 'address')
        ? body.address && String(body.address).trim().length > 0
          ? String(body.address).trim()
          : null
        : existing.address;

    if (!fullName || fullName.length > 100) {
      await conn.rollback();
      return { statusCode: 400, error: 'fullName must be 1..100 characters' };
    }
    if (!phone || phone.length > 20) {
      await conn.rollback();
      return { statusCode: 400, error: 'phone must be 1..20 characters' };
    }

    if (email && email !== existing.email) {
      const [dup] = await conn.query(
        'SELECT customer_id FROM customers WHERE LOWER(email) = ? AND customer_id <> ? LIMIT 1',
        [email, customerId]
      );
      if (dup.length > 0) {
        await conn.rollback();
        return {
          statusCode: 409,
          code: 'DUPLICATE_EMAIL',
          error: 'Another customer already uses this email',
        };
      }
    }

    await conn.query(
      `UPDATE customers
          SET full_name = ?, phone = ?, email = ?, address = ?
        WHERE customer_id = ?`,
      [fullName, phone, email, address, customerId]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'CUSTOMER_UPDATED', 'customers', ?, ?)`,
      [
        actorUser.userId,
        String(customerId),
        JSON.stringify({ fullName, phone, email, address }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 200,
      data: {
        customer: {
          customerId,
          fullName,
          phone,
          email,
          address,
          isActive: Boolean(existing.is_active),
          hasLogin: existing.user_id !== null && existing.user_id !== undefined,
        },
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
 * Soft-deactivates a customer (NFR-05: preserves all past orders & invoices).
 * Also disables linked `users.is_active = 0` so deactivated login is blocked immediately
 * and invalidates any unused activation tokens.
 */
async function deactivateCustomer({ customerId: rawId, actorUser }) {
  const customerId = parsePositiveIntId(rawId);
  if (!customerId) {
    return { statusCode: 400, error: 'Invalid customerId' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [rows] = await conn.query(
      `SELECT customer_id, user_id, is_active
         FROM customers
        WHERE customer_id = ?
        FOR UPDATE`,
      [customerId]
    );
    if (rows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Customer not found' };
    }
    const cust = rows[0];

    await conn.query(
      'UPDATE customers SET is_active = 0 WHERE customer_id = ?',
      [customerId]
    );
    if (cust.user_id) {
      await conn.query('UPDATE users SET is_active = 0 WHERE user_id = ?', [
        cust.user_id,
      ]);
    }
    // Expire any pending activation tokens
    await conn.query(
      `UPDATE customer_activation_tokens
          SET consumed_at = CURRENT_TIMESTAMP
        WHERE customer_id = ? AND consumed_at IS NULL`,
      [customerId]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'CUSTOMER_DEACTIVATED', 'customers', ?, ?)`,
      [
        actorUser.userId,
        String(customerId),
        JSON.stringify({ isActive: false }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 200,
      data: { customerId, isActive: false },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

/**
 * Generates a high-entropy single-use activation token for an unlinked active customer.
 * Stores ONLY SHA-256(token) in `customer_activation_tokens`; returns plaintext token ONCE
 * to the authorized advisor for local handoff. Never logs the token anywhere.
 */
async function issueCustomerActivationToken({ customerId: rawId, actorUser }) {
  const customerId = parsePositiveIntId(rawId);
  if (!customerId) {
    return { statusCode: 400, error: 'Invalid customerId' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [rows] = await conn.query(
      `SELECT customer_id, user_id, is_active, full_name
         FROM customers
        WHERE customer_id = ?
        FOR UPDATE`,
      [customerId]
    );
    if (rows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Customer not found' };
    }
    const cust = rows[0];
    if (!cust.is_active) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_INACTIVE',
        error: 'Cannot provision login for a deactivated customer',
      };
    }
    if (cust.user_id !== null && cust.user_id !== undefined) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_ALREADY_HAS_LOGIN',
        error: 'This customer already has a linked login account',
      };
    }

    // Invalidate any prior unused tokens for this customer
    await conn.query(
      `UPDATE customer_activation_tokens
          SET consumed_at = CURRENT_TIMESTAMP
        WHERE customer_id = ? AND consumed_at IS NULL`,
      [customerId]
    );

    const plaintextToken = crypto.randomBytes(24).toString('base64url');
    const tokenHash = sha256Hex(plaintextToken);

    const [ins] = await conn.query(
      `INSERT INTO customer_activation_tokens
         (customer_id, token_hash, created_by, expires_at)
       VALUES (?, ?, ?, DATE_ADD(CURRENT_TIMESTAMP, INTERVAL 24 HOUR))`,
      [customerId, tokenHash, actorUser.userId]
    );

    const [[tokenRow]] = await conn.query(
      'SELECT expires_at FROM customer_activation_tokens WHERE token_id = ?',
      [ins.insertId]
    );

    // Audit log records ONLY metadata — NEVER the plaintext token or hash
    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'ACTIVATION_TOKEN_ISSUED', 'customers', ?, ?)`,
      [
        actorUser.userId,
        String(customerId),
        JSON.stringify({ expiresAt: toIsoOrNull(tokenRow.expires_at) }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 201,
      data: {
        customerId,
        customerName: cust.full_name,
        activationToken: plaintextToken,
        expiresAt: toIsoOrNull(tokenRow.expires_at),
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
 * Public owner self-activation using a single-use, expiring activation token.
 * Consumes the token in the exact same transaction that creates the `users` row
 * (salted scrypt password) and links `customers.user_id`.
 */
async function activateCustomerAccount({ body }) {
  const rawToken =
    body && typeof body.token === 'string' ? body.token.trim() : '';
  const username =
    body && typeof body.username === 'string' ? body.username.trim() : '';
  const password =
    body && typeof body.password === 'string' ? body.password : '';

  if (!rawToken || rawToken.length < 16) {
    return { statusCode: 400, error: 'Valid activation token is required' };
  }
  if (!username || username.length < 3 || username.length > 50 || /\s/.test(username)) {
    return {
      statusCode: 400,
      error: 'username must be 3..50 non-whitespace characters',
    };
  }
  if (password.length < 8 || password.length > 128) {
    return {
      statusCode: 400,
      error: 'password must be 8..128 characters',
    };
  }

  const tokenHash = sha256Hex(rawToken);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [tokenRows] = await conn.query(
      `SELECT token_id, customer_id, expires_at, consumed_at,
              (expires_at <= CURRENT_TIMESTAMP) AS is_expired
         FROM customer_activation_tokens
        WHERE token_hash = ?
        FOR UPDATE`,
      [tokenHash]
    );
    if (tokenRows.length === 0) {
      await conn.rollback();
      return {
        statusCode: 400,
        code: 'INVALID_ACTIVATION_TOKEN',
        error: 'Activation token is invalid, expired, or already used',
      };
    }
    const tokenRow = tokenRows[0];
    if (tokenRow.consumed_at !== null || Number(tokenRow.is_expired) === 1) {
      await conn.rollback();
      return {
        statusCode: 400,
        code: 'INVALID_ACTIVATION_TOKEN',
        error: 'Activation token is invalid, expired, or already used',
      };
    }

    const [custRows] = await conn.query(
      `SELECT customer_id, user_id, email, is_active
         FROM customers
        WHERE customer_id = ?
        FOR UPDATE`,
      [tokenRow.customer_id]
    );
    if (custRows.length === 0 || !custRows[0].is_active) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_INACTIVE',
        error: 'Customer profile is inactive',
      };
    }
    if (custRows[0].user_id !== null && custRows[0].user_id !== undefined) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_ALREADY_HAS_LOGIN',
        error: 'Customer account is already activated',
      };
    }

    const [dupUser] = await conn.query(
      'SELECT user_id FROM users WHERE LOWER(username) = LOWER(?) LIMIT 1',
      [username]
    );
    if (dupUser.length > 0) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'USERNAME_TAKEN',
        error: 'Username is already taken',
      };
    }

    const userEmail =
      custRows[0].email || `${username.toLowerCase()}@autocare.local`;
    const [dupUserEmail] = await conn.query(
      'SELECT user_id FROM users WHERE LOWER(email) = LOWER(?) LIMIT 1',
      [userEmail]
    );
    const finalUserEmail =
      dupUserEmail.length > 0
        ? `${username.toLowerCase()}.${tokenRow.customer_id}@autocare.local`
        : userEmail;

    const pwHash = hashPassword(password);
    const [userIns] = await conn.query(
      `INSERT INTO users (username, email, password_hash, role, is_active)
       VALUES (?, ?, ?, 'CUSTOMER', 1)`,
      [username, finalUserEmail, pwHash]
    );
    const newUserId = Number(userIns.insertId);

    await conn.query(
      'UPDATE customers SET user_id = ? WHERE customer_id = ?',
      [newUserId, tokenRow.customer_id]
    );

    await conn.query(
      'UPDATE customer_activation_tokens SET consumed_at = CURRENT_TIMESTAMP WHERE token_id = ?',
      [tokenRow.token_id]
    );

    await conn.query(
      `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
       VALUES (?, 'CUSTOMER_ACCOUNT_ACTIVATED', 'customers', ?, ?)`,
      [
        newUserId,
        String(tokenRow.customer_id),
        JSON.stringify({ userId: newUserId, username }),
      ]
    );

    await conn.commit();
    return {
      statusCode: 201,
      data: {
        activated: true,
        userId: newUserId,
        username,
        customerId: Number(tokenRow.customer_id),
      },
    };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      return {
        statusCode: 409,
        code: 'USERNAME_TAKEN',
        error: 'Username or email is already registered',
      };
    }
    throw err;
  } finally {
    conn.release();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-02: Advisor Vehicle Registration (Canonicalized Duplicate Plate/VIN Guard)
// ─────────────────────────────────────────────────────────────────────────────

async function _insertVehicleInTx(conn, { customerId, body, actorUserId }) {
  const plateNumber = canonicalizePlate(body && body.plateNumber);
  const vin = canonicalizeVin(body && body.vin);
  const make = body && typeof body.make === 'string' ? body.make.trim() : '';
  const model = body && typeof body.model === 'string' ? body.model.trim() : '';
  const modelYear = Number(body && body.modelYear);
  const odometerRaw =
    body && body.currentOdometerKm !== undefined && body.currentOdometerKm !== null
      ? Number(body.currentOdometerKm)
      : 0;

  if (!plateNumber || plateNumber.length > 20) {
    return { statusCode: 400, error: 'plateNumber is required (1..20 characters)' };
  }
  if (vin !== null && (vin.length < 5 || vin.length > 17)) {
    return { statusCode: 400, error: 'vin must be 5..17 characters when provided' };
  }
  if (!make || make.length > 50 || !model || model.length > 50) {
    return { statusCode: 400, error: 'make and model are required (1..50 characters)' };
  }
  if (!Number.isInteger(modelYear) || modelYear < 1886 || modelYear > 2100) {
    return { statusCode: 400, error: 'modelYear must be an integer between 1886 and 2100' };
  }
  if (!Number.isInteger(odometerRaw) || odometerRaw < 0) {
    return { statusCode: 400, error: 'currentOdometerKm must be a non-negative integer' };
  }

  const [custRows] = await conn.query(
    'SELECT customer_id, is_active FROM customers WHERE customer_id = ? FOR UPDATE',
    [customerId]
  );
  if (custRows.length === 0) {
    return { statusCode: 404, error: 'Customer not found' };
  }
  if (!custRows[0].is_active) {
    return {
      statusCode: 409,
      code: 'CUSTOMER_INACTIVE',
      error: 'Cannot register a vehicle for a deactivated customer',
    };
  }

  // Canonicalized duplicate plate check (case- & whitespace/hyphen-insensitive)
  const targetPlateKey = plateCompareKey(plateNumber);
  const [plateRows] = await conn.query(
    `SELECT vehicle_id, plate_number
       FROM vehicles
      WHERE REPLACE(REPLACE(UPPER(plate_number), ' ', ''), '-', '') = ?
      LIMIT 1`,
    [targetPlateKey]
  );
  if (plateRows.length > 0) {
    return {
      statusCode: 409,
      code: 'DUPLICATE_PLATE',
      error: `A vehicle with plate number ${plateNumber} is already registered`,
    };
  }

  // Canonicalized duplicate VIN check
  if (vin !== null) {
    const [vinRows] = await conn.query(
      'SELECT vehicle_id FROM vehicles WHERE UPPER(vin) = ? LIMIT 1',
      [vin]
    );
    if (vinRows.length > 0) {
      return {
        statusCode: 409,
        code: 'DUPLICATE_VIN',
        error: `A vehicle with VIN ${vin} is already registered`,
      };
    }
  }

  const [ins] = await conn.query(
    `INSERT INTO vehicles
       (customer_id, plate_number, vin, make, model, model_year, current_odometer_km, is_active)
     VALUES (?, ?, ?, ?, ?, ?, ?, 1)`,
    [customerId, plateNumber, vin, make, model, modelYear, odometerRaw]
  );
  const vehicleId = Number(ins.insertId);

  await conn.query(
    `INSERT INTO audit_logs (user_id, action, entity_name, entity_id, new_values)
     VALUES (?, 'VEHICLE_REGISTERED', 'vehicles', ?, ?)`,
    [
      actorUserId,
      String(vehicleId),
      JSON.stringify({ customerId, plateNumber, vin, make, model, modelYear }),
    ]
  );

  return {
    statusCode: 201,
    vehicle: {
      vehicleId,
      customerId,
      plateNumber,
      vin,
      make,
      model,
      modelYear,
      currentOdometerKm: odometerRaw,
      isActive: true,
    },
  };
}

async function registerVehicle({ customerId: rawId, actorUser, body }) {
  const customerId = parsePositiveIntId(rawId);
  if (!customerId) {
    return { statusCode: 400, error: 'Invalid customerId' };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const res = await _insertVehicleInTx(conn, {
      customerId,
      body,
      actorUserId: actorUser.userId,
    });
    if (res.error) {
      await conn.rollback();
      return res;
    }
    await conn.commit();
    return { statusCode: 201, data: { vehicle: res.vehicle } };
  } catch (err) {
    await conn.rollback();
    if (err && err.code === 'ER_DUP_ENTRY') {
      const msg = String(err.sqlMessage || '');
      const isVin = msg.includes('uq_vehicles_vin');
      return {
        statusCode: 409,
        code: isVin ? 'DUPLICATE_VIN' : 'DUPLICATE_PLATE',
        error: isVin
          ? 'A vehicle with this VIN is already registered'
          : 'A vehicle with this license plate is already registered',
      };
    }
    throw err;
  } finally {
    conn.release();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-03 & FR-04: Appointments & Transactional Check-In Conversion
// ─────────────────────────────────────────────────────────────────────────────

async function listActiveServiceTypes() {
  const [rows] = await pool.query(
    `SELECT service_type_id, name, description, standard_price,
            estimated_duration_min, interval_km, interval_days
       FROM service_types
      WHERE is_active = 1
      ORDER BY service_type_id ASC`
  );
  return {
    statusCode: 200,
    data: {
      serviceTypes: rows.map((r) => ({
        serviceTypeId: Number(r.service_type_id),
        name: r.name,
        description: r.description || null,
        standardPrice: String(r.standard_price),
        estimatedDurationMin: r.estimated_duration_min
          ? Number(r.estimated_duration_min)
          : null,
        intervalKm: r.interval_km ? Number(r.interval_km) : null,
        intervalDays: r.interval_days ? Number(r.interval_days) : null,
      })),
    },
  };
}

async function listAppointments({ actorUser }) {
  const params = [];
  let where = 'WHERE 1=1';

  if (actorUser.role === 'CUSTOMER') {
    const [custs] = await pool.query(
      'SELECT customer_id FROM customers WHERE user_id = ? AND is_active = 1 LIMIT 1',
      [actorUser.userId]
    );
    if (custs.length === 0) {
      return { statusCode: 403, error: 'Active customer profile not found' };
    }
    where += ' AND a.customer_id = ?';
    params.push(Number(custs[0].customer_id));
  }

  const [rows] = await pool.query(
    `SELECT a.appointment_id, a.customer_id, a.vehicle_id, a.requested_datetime,
            a.problem_description, a.status, a.created_at,
            c.full_name AS customer_name,
            v.plate_number, v.make, v.model, v.model_year, v.current_odometer_km,
            so.service_order_id AS converted_order_id
       FROM appointments a
       JOIN customers c ON c.customer_id = a.customer_id
       JOIN vehicles v ON v.vehicle_id = a.vehicle_id
       LEFT JOIN service_orders so ON so.appointment_id = a.appointment_id
      ${where}
      ORDER BY a.appointment_id DESC
      LIMIT 100`,
    params
  );

  const apptIds = rows.map((r) => Number(r.appointment_id));
  const svcMap = new Map();
  if (apptIds.length > 0) {
    const [svcRows] = await pool.query(
      `SELECT aps.appointment_id, st.service_type_id, st.name
         FROM appointment_services aps
         JOIN service_types st ON st.service_type_id = aps.service_type_id
        WHERE aps.appointment_id IN (?)
        ORDER BY aps.appointment_service_id ASC`,
      [apptIds]
    );
    for (const s of svcRows) {
      const aid = Number(s.appointment_id);
      if (!svcMap.has(aid)) svcMap.set(aid, []);
      svcMap.get(aid).push({
        serviceTypeId: Number(s.service_type_id),
        name: s.name,
      });
    }
  }

  return {
    statusCode: 200,
    data: {
      appointments: rows.map((r) => ({
        appointmentId: Number(r.appointment_id),
        appointmentNumber: formatAppointmentNumber(
          r.appointment_id,
          r.requested_datetime
        ),
        customerId: Number(r.customer_id),
        customerName: r.customer_name,
        vehicleId: Number(r.vehicle_id),
        plateNumber: r.plate_number,
        vehicleName: `${r.model_year} ${r.make} ${r.model}`,
        currentOdometerKm: Number(r.current_odometer_km || 0),
        requestedDatetime: toIsoOrNull(r.requested_datetime),
        problemDescription: r.problem_description,
        status: r.status,
        convertedServiceOrderId: r.converted_order_id
          ? Number(r.converted_order_id)
          : null,
        requestedServices: svcMap.get(Number(r.appointment_id)) || [],
      })),
    },
  };
}

async function bookAppointment({ actorUser, body }) {
  const vehicleId = parsePositiveIntId(body && body.vehicleId);
  const problemDescription =
    body && typeof body.problemDescription === 'string'
      ? body.problemDescription.trim()
      : '';
  const dtRes = parseExplicitTzToMysqlUtc(body && body.requestedDatetime);
  const rawServiceIds = Array.isArray(body && body.serviceTypeIds)
    ? body.serviceTypeIds
    : [];

  if (!vehicleId) {
    return { statusCode: 400, error: 'Valid vehicleId is required' };
  }
  if (!dtRes.ok) {
    return { statusCode: 400, error: dtRes.error };
  }
  if (!problemDescription || problemDescription.length > 2000) {
    return {
      statusCode: 400,
      error: 'problemDescription is required (1..2000 characters)',
    };
  }
  const uniqueSvcIds = [
    ...new Set(rawServiceIds.map(parsePositiveIntId).filter(Boolean)),
  ];
  if (uniqueSvcIds.length === 0) {
    return {
      statusCode: 400,
      error: 'At least one valid serviceTypeId is required',
    };
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const [vehRows] = await conn.query(
      `SELECT v.vehicle_id, v.customer_id, v.is_active AS vehicle_active,
              c.user_id AS customer_user_id, c.is_active AS customer_active
         FROM vehicles v
         JOIN customers c ON c.customer_id = v.customer_id
        WHERE v.vehicle_id = ?
        FOR UPDATE`,
      [vehicleId]
    );

    if (actorUser.role === 'CUSTOMER') {
      if (
        vehRows.length === 0 ||
        Number(vehRows[0].customer_user_id) !== Number(actorUser.userId)
      ) {
        await conn.rollback();
        return {
          statusCode: 403,
          error: 'Forbidden: you can only book appointments for your own vehicles',
        };
      }
    } else if (vehRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Vehicle not found' };
    }

    const veh = vehRows[0];
    if (!veh.customer_active || !veh.vehicle_active) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'INACTIVE_CUSTOMER_OR_VEHICLE',
        error: 'Customer and vehicle must both be active to book an appointment',
      };
    }

    const [svcRows] = await conn.query(
      'SELECT service_type_id, name FROM service_types WHERE service_type_id IN (?) AND is_active = 1',
      [uniqueSvcIds]
    );
    if (svcRows.length !== uniqueSvcIds.length) {
      await conn.rollback();
      return {
        statusCode: 400,
        error: 'One or more requested service types are invalid or inactive',
      };
    }

    const [ins] = await conn.query(
      `INSERT INTO appointments
         (customer_id, vehicle_id, requested_datetime, problem_description, status, created_by)
       VALUES (?, ?, ?, ?, 'BOOKED', ?)`,
      [
        veh.customer_id,
        vehicleId,
        dtRes.mysqlUtc,
        problemDescription,
        actorUser.userId,
      ]
    );
    const appointmentId = Number(ins.insertId);

    for (const sid of uniqueSvcIds) {
      await conn.query(
        'INSERT INTO appointment_services (appointment_id, service_type_id) VALUES (?, ?)',
        [appointmentId, sid]
      );
    }

    await conn.commit();
    return {
      statusCode: 201,
      data: {
        appointment: {
          appointmentId,
          appointmentNumber: formatAppointmentNumber(
            appointmentId,
            body.requestedDatetime
          ),
          customerId: Number(veh.customer_id),
          vehicleId,
          requestedDatetime: new Date(body.requestedDatetime.trim()).toISOString(),
          problemDescription,
          status: 'BOOKED',
          requestedServices: svcRows.map((s) => ({
            serviceTypeId: Number(s.service_type_id),
            name: s.name,
          })),
        },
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
 * FR-04: Converts an eligible `BOOKED` appointment into EXACTLY ONE `PENDING` service order
 * under `appointments ... FOR UPDATE` lock (preventing duplicate order creation under retries/concurrency).
 */
async function convertAppointmentToOrder({
  appointmentId: rawId,
  actorUser,
  body,
}) {
  const appointmentId = parsePositiveIntId(rawId);
  if (!appointmentId) {
    return { statusCode: 400, error: 'Invalid appointmentId' };
  }

  const odometerInKm = Number(body && body.odometerInKm);
  if (!Number.isInteger(odometerInKm) || odometerInKm < 0) {
    return {
      statusCode: 400,
      error: 'odometerInKm must be a non-negative integer',
    };
  }

  let estMysqlUtc = null;
  if (
    body &&
    body.estimatedCompletion !== undefined &&
    body.estimatedCompletion !== null &&
    String(body.estimatedCompletion).trim() !== ''
  ) {
    const dtRes = parseExplicitTzToMysqlUtc(body.estimatedCompletion);
    if (!dtRes.ok) {
      return { statusCode: 400, error: dtRes.error };
    }
    estMysqlUtc = dtRes.mysqlUtc;
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Lock appointment FIRST to guarantee strictly at most 1 service order per appointment
    const [apptRows] = await conn.query(
      `SELECT appointment_id, customer_id, vehicle_id, requested_datetime,
              problem_description, status
         FROM appointments
        WHERE appointment_id = ?
        FOR UPDATE`,
      [appointmentId]
    );
    if (apptRows.length === 0) {
      await conn.rollback();
      return { statusCode: 404, error: 'Appointment not found' };
    }
    const appt = apptRows[0];

    const [existingOrderRows] = await conn.query(
      'SELECT service_order_id FROM service_orders WHERE appointment_id = ? LIMIT 1',
      [appointmentId]
    );
    if (existingOrderRows.length > 0 || appt.status !== 'BOOKED') {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'APPOINTMENT_ALREADY_CONVERTED',
        error:
          existingOrderRows.length > 0
            ? 'This appointment has already been converted into a service order'
            : `Cannot check in appointment with status ${appt.status}`,
      };
    }

    const [[cust]] = await conn.query(
      'SELECT customer_id, is_active FROM customers WHERE customer_id = ? FOR UPDATE',
      [appt.customer_id]
    );
    const [[veh]] = await conn.query(
      'SELECT vehicle_id, current_odometer_km, is_active FROM vehicles WHERE vehicle_id = ? FOR UPDATE',
      [appt.vehicle_id]
    );
    if (!cust || !cust.is_active || !veh || !veh.is_active) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'CUSTOMER_INACTIVE',
        error: 'Customer and vehicle must be active for check-in',
      };
    }

    const prevKm = Number(veh.current_odometer_km || 0);
    if (odometerInKm < prevKm) {
      await conn.rollback();
      return {
        statusCode: 409,
        code: 'MILEAGE_REGRESSION',
        error: `odometerInKm (${odometerInKm}) cannot be less than last recorded mileage (${prevKm})`,
      };
    }

    const reportedProblem =
      body &&
      typeof body.reportedProblem === 'string' &&
      body.reportedProblem.trim().length > 0
        ? body.reportedProblem.trim()
        : appt.problem_description;

    const [soIns] = await conn.query(
      `INSERT INTO service_orders
         (appointment_id, vehicle_id, customer_id, advisor_id, odometer_in_km,
          reported_problem, status, estimated_cost, estimate_approved, estimated_completion)
       VALUES (?, ?, ?, ?, ?, ?, 'PENDING', 0.00, NULL, ?)`,
      [
        appointmentId,
        appt.vehicle_id,
        appt.customer_id,
        actorUser.employeeId,
        odometerInKm,
        reportedProblem,
        estMysqlUtc,
      ]
    );
    const serviceOrderId = Number(soIns.insertId);

    await conn.query(
      "UPDATE appointments SET status = 'ARRIVED' WHERE appointment_id = ?",
      [appointmentId]
    );

    await conn.query(
      'UPDATE vehicles SET current_odometer_km = ? WHERE vehicle_id = ?',
      [odometerInKm, appt.vehicle_id]
    );

    await conn.query(
      `INSERT INTO vehicle_mileage_history
         (vehicle_id, service_order_id, odometer_km, recorded_by)
       VALUES (?, ?, ?, ?)`,
      [appt.vehicle_id, serviceOrderId, odometerInKm, actorUser.userId]
    );

    await conn.query(
      `INSERT INTO status_history
         (service_order_id, old_status, new_status, changed_by, reason)
       VALUES (?, NULL, 'PENDING', ?, 'Appointment check-in')`,
      [serviceOrderId, actorUser.userId]
    );

    await conn.commit();
    return {
      statusCode: 201,
      data: {
        serviceOrderId,
        orderNumber: formatOrderNumber(serviceOrderId, new Date()),
        appointmentId,
        status: 'PENDING',
        odometerInKm,
      },
    };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FR-15: Customer Vehicles & Per-Vehicle Maintenance History
// ─────────────────────────────────────────────────────────────────────────────

async function getCustomerVehicles({ actorUser }) {
  const [custs] = await pool.query(
    'SELECT customer_id FROM customers WHERE user_id = ? AND is_active = 1 LIMIT 1',
    [actorUser.userId]
  );
  if (custs.length === 0) {
    return { statusCode: 403, error: 'Active customer profile not found' };
  }
  const customerId = Number(custs[0].customer_id);

  const [rows] = await pool.query(
    `SELECT v.vehicle_id, v.plate_number, v.vin, v.make, v.model,
            v.model_year, v.current_odometer_km,
            (SELECT COUNT(*) FROM service_orders so
              WHERE so.vehicle_id = v.vehicle_id AND so.is_archived = 0) AS order_count
       FROM vehicles v
      WHERE v.customer_id = ? AND v.is_active = 1
      ORDER BY v.vehicle_id ASC`,
    [customerId]
  );

  return {
    statusCode: 200,
    data: {
      vehicles: rows.map((v) => ({
        vehicleId: Number(v.vehicle_id),
        plateNumber: v.plate_number,
        vin: v.vin || null,
        make: v.make,
        model: v.model,
        modelYear: Number(v.model_year),
        currentOdometerKm: Number(v.current_odometer_km || 0),
        orderCount: Number(v.order_count || 0),
      })),
    },
  };
}

/**
 * FR-15: Per-vehicle maintenance history (date, mileage, completed services,
 * consumed parts, costs, and invoice linkage).
 * - CUSTOMER: owner-only (403-before-404) with strict DTO sanitization.
 * - SERVICE_ADVISOR: can inspect any vehicle's history.
 */
async function getVehicleHistory({ vehicleId: rawId, actorUser }) {
  const vehicleId = parsePositiveIntId(rawId);
  if (!vehicleId) {
    return { statusCode: 400, error: 'Invalid vehicleId' };
  }

  const [vehRows] = await pool.query(
    `SELECT v.vehicle_id, v.customer_id, v.plate_number, v.vin, v.make, v.model,
            v.model_year, v.current_odometer_km, c.user_id AS customer_user_id,
            c.full_name AS customer_name
       FROM vehicles v
       JOIN customers c ON c.customer_id = v.customer_id
      WHERE v.vehicle_id = ?
      LIMIT 1`,
    [vehicleId]
  );

  if (actorUser.role === 'CUSTOMER') {
    if (
      vehRows.length === 0 ||
      Number(vehRows[0].customer_user_id) !== Number(actorUser.userId)
    ) {
      return {
        statusCode: 403,
        error: 'Forbidden: you can only view history for your own vehicles',
      };
    }
  } else if (vehRows.length === 0) {
    return { statusCode: 404, error: 'Vehicle not found' };
  }

  const veh = vehRows[0];
  const currency = config.serviceCenterCurrency || 'EGP';

  const [orders] = await pool.query(
    `SELECT so.service_order_id, so.status, so.received_at, so.completed_at,
            so.delivered_at, so.delivered_to, so.odometer_in_km,
            so.final_cost, so.estimated_cost,
            inv.invoice_id, inv.invoice_number, inv.payment_status AS invoice_payment_status,
            inv.total_amount AS invoice_total_amount
       FROM service_orders so
       LEFT JOIN invoices inv ON inv.service_order_id = so.service_order_id
      WHERE so.vehicle_id = ? AND so.is_archived = 0
      ORDER BY so.received_at DESC, so.service_order_id DESC`,
    [vehicleId]
  );

  const orderIds = orders.map((o) => Number(o.service_order_id));
  const svcByOrder = new Map();
  const partsByOrder = new Map();

  if (orderIds.length > 0) {
    const [svcRows] = await pool.query(
      `SELECT soi.service_order_id, st.name AS service_name,
              soi.quantity, soi.price_charged, soi.work_status
         FROM service_order_items soi
         JOIN service_types st ON st.service_type_id = soi.service_type_id
        WHERE soi.service_order_id IN (?)
          AND soi.work_status <> 'CANCELLED'
        ORDER BY soi.item_id ASC`,
      [orderIds]
    );
    for (const s of svcRows) {
      const oid = Number(s.service_order_id);
      if (!svcByOrder.has(oid)) svcByOrder.set(oid, []);
      const qRes = parseQuantityStringToHundredths(String(s.quantity));
      const pRes = parseMoneyStringToCents(String(s.price_charged));
      const lineTotal =
        qRes.ok && pRes.ok
          ? formatScaled2(computeLineTotalCents(qRes.hundredths, pRes.cents).cents)
          : String(s.price_charged);
      // Customer-safe DTO: zero item_id, labor_minutes, or work_notes
      svcByOrder.get(oid).push({
        name: s.service_name,
        quantity: String(s.quantity),
        unitPrice: String(s.price_charged),
        lineTotal,
      });
    }

    const [partRows] = await pool.query(
      `SELECT pu.service_order_id, sp.name AS part_name, sp.part_number,
              pu.quantity_used, pu.unit_price_charged
         FROM part_usage pu
         JOIN spare_parts sp ON sp.part_id = pu.part_id
        WHERE pu.service_order_id IN (?)
          AND pu.status = 'USED'
        ORDER BY pu.part_usage_id ASC`,
      [orderIds]
    );
    for (const p of partRows) {
      const oid = Number(p.service_order_id);
      if (!partsByOrder.has(oid)) partsByOrder.set(oid, []);
      const pRes = parseMoneyStringToCents(String(p.unit_price_charged));
      const lineTotal = pRes.ok
        ? formatScaled2(BigInt(p.quantity_used) * pRes.cents)
        : String(p.unit_price_charged);
      // Customer-safe DTO: zero part_usage_id or part_usage.notes
      partsByOrder.get(oid).push({
        name: p.part_name,
        partNumber: p.part_number,
        quantityUsed: Number(p.quantity_used),
        unitPrice: String(p.unit_price_charged),
        lineTotal,
      });
    }
  }

  return {
    statusCode: 200,
    data: {
      currency,
      vehicle: {
        vehicleId: Number(veh.vehicle_id),
        plateNumber: veh.plate_number,
        vin: veh.vin || null,
        make: veh.make,
        model: veh.model,
        modelYear: Number(veh.model_year),
        currentOdometerKm: Number(veh.current_odometer_km || 0),
        ...(actorUser.role === 'SERVICE_ADVISOR'
          ? { customerName: veh.customer_name }
          : {}),
      },
      history: orders.map((o) => {
        const oid = Number(o.service_order_id);
        return {
          serviceOrderId: oid,
          orderNumber: formatOrderNumber(oid, o.received_at),
          status: o.status,
          receivedAt: toIsoOrNull(o.received_at),
          completedAt: toIsoOrNull(o.completed_at),
          deliveredAt: toIsoOrNull(o.delivered_at),
          deliveredTo: o.delivered_to || null,
          odometerInKm: Number(o.odometer_in_km),
          finalCost:
            o.final_cost !== null && o.final_cost !== undefined
              ? String(o.final_cost)
              : null,
          hasInvoice: Boolean(o.invoice_id),
          invoiceNumber: o.invoice_number || null,
          invoicePaymentStatus: o.invoice_payment_status || null,
          invoiceTotalAmount: o.invoice_total_amount
            ? String(o.invoice_total_amount)
            : null,
          services: svcByOrder.get(oid) || [],
          parts: partsByOrder.get(oid) || [],
        };
      }),
    },
  };
}

module.exports = {
  searchCustomers,
  createCustomer,
  updateCustomer,
  deactivateCustomer,
  issueCustomerActivationToken,
  activateCustomerAccount,
  registerVehicle,
  listActiveServiceTypes,
  listAppointments,
  bookAppointment,
  convertAppointmentToOrder,
  getCustomerVehicles,
  getVehicleHistory,
};
