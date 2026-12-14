/**
 * Exact fixed-precision money and quantity math using BigInt minor units.
 * Avoids IEEE-754 floating-point drift and enforces DECIMAL(12,2) / DECIMAL(10,2)
 * database ceilings (`9999999999.99` max monetary value).
 */

const DECIMAL_2_REGEX = /^\d+(?:\.\d{1,2})?$/;

// Max value for MySQL DECIMAL(12,2): 9,999,999,999.99 => 999999999999 cents
const MAX_MONEY_CENTS = 999999999999n;

// Max value for MySQL DECIMAL(10,2): 99,999,999.99 => 9999999999 hundredths
const MAX_QTY_HUNDREDTHS = 9999999999n;

function _parseDecimal2ToScaledBigInt(raw) {
  if (typeof raw !== 'string') {
    return null;
  }
  const trimmed = raw.trim();
  if (!DECIMAL_2_REGEX.test(trimmed)) {
    return null;
  }
  const [intPart, fracPart = ''] = trimmed.split('.');
  const paddedFrac = fracPart.padEnd(2, '0');
  return BigInt(intPart) * 100n + BigInt(paddedFrac);
}

/**
 * Parses an exact decimal string (e.g. "1250.50") into integer minor units (cents).
 * Rejects JS numbers to prevent binary float precision bugs on the wire.
 */
function parseMoneyStringToCents(raw) {
  const cents = _parseDecimal2ToScaledBigInt(raw);
  if (cents === null) {
    return { ok: false, error: 'Monetary amount must be an exact non-negative decimal string (up to 2 decimal places)' };
  }
  if (cents > MAX_MONEY_CENTS) {
    return { ok: false, error: 'Monetary amount exceeds DECIMAL(12,2) limit (9999999999.99)' };
  }
  return { ok: true, cents };
}

/**
 * Parses a positive quantity decimal string (up to 2 decimal places, matching
 * `service_order_items.quantity DECIMAL(10,2)`) into hundredths (e.g. "1.50" -> 150n).
 */
function parseQuantityStringToHundredths(raw) {
  const scaled = _parseDecimal2ToScaledBigInt(raw);
  if (scaled === null || scaled <= 0n) {
    return { ok: false, error: 'Quantity must be a positive decimal string (up to 2 decimal places)' };
  }
  if (scaled > MAX_QTY_HUNDREDTHS) {
    return { ok: false, error: 'Quantity exceeds DECIMAL(10,2) limit' };
  }
  return { ok: true, hundredths: scaled };
}

/**
 * Deterministic round-half-up line total in cents:
 *   lineTotalCents = floor((qtyHundredths * unitPriceCents + 50) / 100)
 */
function computeLineTotalCents(qtyHundredths, unitPriceCents) {
  const lineTotalCents = (qtyHundredths * unitPriceCents + 50n) / 100n;
  if (lineTotalCents > MAX_MONEY_CENTS) {
    return { ok: false, error: 'Line total exceeds DECIMAL(12,2) limit (9999999999.99)' };
  }
  return { ok: true, cents: lineTotalCents };
}

function formatScaled2(scaledBigInt) {
  const val = typeof scaledBigInt === 'bigint' ? scaledBigInt : BigInt(scaledBigInt);
  const whole = val / 100n;
  const frac = (val % 100n).toString().padStart(2, '0');
  return `${whole.toString()}.${frac}`;
}

module.exports = {
  MAX_MONEY_CENTS,
  MAX_QTY_HUNDREDTHS,
  parseMoneyStringToCents,
  parseQuantityStringToHundredths,
  computeLineTotalCents,
  formatScaled2,
};
