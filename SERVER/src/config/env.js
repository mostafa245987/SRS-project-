const path = require('node:path');
const { isIP } = require('node:net');

const hosted = !!process.env.VERCEL || process.env.NODE_ENV === 'production';
if (!hosted && process.env.NODE_ENV !== 'test') {
  require('dotenv').config({ path: path.resolve(__dirname, '../../.env') });
}
const env = process.env;

function required(key) {
  if (!env[key]?.trim()) throw new Error('Missing server setting: ' + key);
  return env[key];
}

function positiveInt(key, fallback, limit = Number.MAX_SAFE_INTEGER) {
  const value = Number(env[key] ?? fallback);
  if (!Number.isSafeInteger(value) || value < 1 || value > limit) {
    throw new Error('Invalid server setting: ' + key);
  }
  return value;
}

const dbHost = hosted ? required('DB_HOST') : env.DB_HOST || '127.0.0.1';
const local = ['localhost', '127.0.0.1', '::1'].includes(dbHost);
const tls = hosted || !local || env.DB_TLS === 'true';
if (hosted && (local || env.DB_TLS === 'false')) {
  throw new Error('Hosted MySQL requires a remote TLS endpoint.');
}
if (tls && isIP(dbHost)) {
  throw new Error('Use a DNS hostname matching the MySQL TLS certificate.');
}
const authSecret = required('AUTH_SECRET');
if (hosted && Buffer.byteLength(authSecret) < 32) {
  throw new Error('Set a new high-entropy AUTH_SECRET of at least 32 bytes.');
}
const user = required('DB_USER');
if (['root', 'avnadmin'].includes(user.trim().toLowerCase())) {
  throw new Error('Use a dedicated, least-privilege MySQL account.');
}

module.exports = {
  hosted,
  host: env.HOST || '127.0.0.1',
  port: Number(env.PORT || 3000),
  serviceCenterTimeZone: env.SERVICE_CENTER_TZ || 'Africa/Cairo',
  serviceCenterUtcOffsetMinutes: Number(env.SERVICE_CENTER_UTC_OFFSET_MINUTES || 120),
  serviceCenterCurrency: (env.SERVICE_CENTER_CURRENCY || 'EGP').toUpperCase(),
  db: {
    host: dbHost,
    port: positiveInt('DB_PORT', 3306, 65535),
    database: hosted ? required('DB_NAME') : env.DB_NAME || 'car_maintenance_dev',
    user,
    password: tls ? required('DB_PASSWORD') : env.DB_PASSWORD || '',
    connectionLimit: positiveInt('DB_POOL_LIMIT', hosted ? 3 : 10, hosted ? 10 : 100),
    ssl: tls ? {
      minVersion: 'TLSv1.2',
      rejectUnauthorized: true,
      verifyIdentity: true,
      ...(env.DB_CA_PEM ? { ca: env.DB_CA_PEM.replace(/\\n/g, '\n') } : {}),
    } : undefined,
  },
  authSecret,
  tokenTtlSeconds: positiveInt('TOKEN_TTL_SECONDS', 43200),
};
