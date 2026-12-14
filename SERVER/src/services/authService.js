const crypto = require('crypto');
const pool = require('../db/pool');
const config = require('../config/env');

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || !storedHash.includes(':')) {
    return false;
  }
  const [salt, keyHex] = storedHash.split(':');
  const expected = Buffer.from(keyHex, 'hex');
  const derived = crypto.scryptSync(password, salt, 64);
  if (expected.length !== derived.length) {
    return false;
  }
  return crypto.timingSafeEqual(expected, derived);
}

function base64UrlEncode(input) {
  return Buffer.from(input).toString('base64url');
}

function signToken(payload) {
  const header = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const nowSec = Math.floor(Date.now() / 1000);
  const body = base64UrlEncode(
    JSON.stringify({
      ...payload,
      iat: nowSec,
      exp: nowSec + config.tokenTtlSeconds,
    })
  );
  const sig = crypto
    .createHmac('sha256', config.authSecret)
    .update(`${header}.${body}`)
    .digest('base64url');
  return `${header}.${body}.${sig}`;
}

function verifyToken(token) {
  if (!token || typeof token !== 'string') {
    return null;
  }
  const parts = token.split('.');
  if (parts.length !== 3) {
    return null;
  }
  const [header, body, sig] = parts;
  const expectedSig = crypto
    .createHmac('sha256', config.authSecret)
    .update(`${header}.${body}`)
    .digest('base64url');

  const sigBuf = Buffer.from(sig);
  const expectedBuf = Buffer.from(expectedSig);
  if (sigBuf.length !== expectedBuf.length) {
    return null;
  }
  if (!crypto.timingSafeEqual(sigBuf, expectedBuf)) {
    return null;
  }

  try {
    const payload = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
    if (!payload.exp || payload.exp < Math.floor(Date.now() / 1000)) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}

const revision = hash => crypto.createHmac('sha256',config.authSecret).update(hash).digest('hex');

async function current(payload) {
  const [[row]] = await pool.query(
    `SELECT u.password_hash, c.customer_id, e.employee_id FROM users u
       LEFT JOIN customers c ON c.user_id=u.user_id AND c.is_active=1
       LEFT JOIN employees e ON e.user_id=u.user_id AND e.is_active=1 AND e.employee_role=u.role
      WHERE u.user_id=? AND u.is_active=1 AND u.role=?`, [payload.userId,payload.role]);
  if (!row || revision(row.password_hash) !== payload.rev) return false;
  return payload.role === 'CUSTOMER'
    ? !!row.customer_id && Number(row.customer_id) === payload.customerId
    : !!row.employee_id && Number(row.employee_id) === payload.employeeId;
}

async function login(username, password) {
  const [rows] = await pool.query(
    `SELECT u.user_id, u.username, u.password_hash, u.role, u.is_active,
            c.customer_id, c.full_name AS customer_name,
            e.employee_id, e.full_name AS employee_name
       FROM users u
       LEFT JOIN customers c ON c.user_id = u.user_id
       LEFT JOIN employees e ON e.user_id = u.user_id
      WHERE u.username = ?
      LIMIT 1`,
    [username]
  );

  if (rows.length === 0) {
    return { error: 'Invalid credentials', statusCode: 401 };
  }

  const user = rows[0];
  if (!user.is_active) {
    return { error: 'Account is inactive', statusCode: 403 };
  }

  if (!verifyPassword(password, user.password_hash)) {
    return { error: 'Invalid credentials', statusCode: 401 };
  }

  await pool.query(
    'UPDATE users SET last_login_at = CURRENT_TIMESTAMP WHERE user_id = ?',
    [user.user_id]
  );

  const fullName = user.customer_name || user.employee_name || user.username;
  const token = signToken({
    rev: revision(user.password_hash),
    userId: Number(user.user_id),
    username: user.username,
    role: user.role,
    customerId: user.customer_id ? Number(user.customer_id) : null,
    employeeId: user.employee_id ? Number(user.employee_id) : null,
  });

  return {
    statusCode: 200,
    data: {
      token,
      user: {
        userId: Number(user.user_id),
        username: user.username,
        role: user.role,
        fullName,
      },
    },
  };
}

module.exports = {
  hashPassword,
  verifyPassword,
  signToken,
  verifyToken,
  current,
  login,
};
