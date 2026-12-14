const crypto = require('node:crypto');
const router = require('express').Router();
const pool = require('./db/pool');
const config = require('./config/env');
const {requireAuth, requireRole} = require('./middleware/auth');
const {hashPassword} = require('./services/authService');
const route = handler => (req,res,next) => handler(req,res).catch(next);
const digest = value => crypto.createHash('sha256').update(value).digest('hex');

function monitor(req,res,next) {
  res.set('Cache-Control','no-store');
  const start = Date.now();
  res.on('finish', () => {
    const ms = Date.now()-start;
    if (config.hosted && (res.statusCode >= 500 || res.statusCode === 429 || ms > 3000)) {
      console.warn(JSON.stringify({status:res.statusCode, route:req.route?.path || 'middleware', ms}));
    }
  });
  next();
}

// Shared across instances. Only trust the platform's overwritten client header on Vercel.
async function limit(req,res,next) {
  if (!config.hosted) return next();
  const auth = /^\/api\/v1\/auth(?:\/|$)/i.test(req.path);
  const ip = (process.env.VERCEL && req.get('x-vercel-forwarded-for')) || req.ip;
  const minute = Math.floor(Date.now()/60000);
  const bucket = crypto.createHmac('sha256',config.authSecret)
    .update(JSON.stringify([ip,auth,minute])).digest('hex');
  try {
    await pool.query('INSERT INTO request_windows VALUES (?,1,?) ON DUPLICATE KEY UPDATE hits=hits+1',[bucket,minute+1]);
    const [[row]] = await pool.query('SELECT hits FROM request_windows WHERE bucket=?',[bucket]);
    if (row.hits === 1) await pool.query('DELETE FROM request_windows WHERE expires_at<? LIMIT 100',[minute]);
    if (row.hits > (auth ? 10 : 120)) {
      return res.set('Retry-After','60').status(429).json({error:'Try again in a minute'});
    }
    return next();
  } catch(error) { return next(error); }
}

router.post('/advisor/customers/:id/recovery',requireAuth,requireRole('SERVICE_ADVISOR'),route(async(req,res)=>{
  if (!/^[1-9]\d*$/.test(req.params.id)) return res.sendStatus(400);
  const code = crypto.randomBytes(24).toString('hex');
  const expiresAt = new Date(Date.now()+15*60000);
  const [result] = await pool.query(
    `INSERT INTO owner_recovery(customer_id,user_id,digest,expires_at,issued_by)
     SELECT c.customer_id,u.user_id,?,?,? FROM customers c JOIN users u ON c.user_id=u.user_id
      WHERE c.customer_id=? AND c.is_active=1 AND u.is_active=1 AND u.role='CUSTOMER'
     ON DUPLICATE KEY UPDATE digest=VALUES(digest),expires_at=VALUES(expires_at),
       user_id=VALUES(user_id),issued_by=VALUES(issued_by)`,
    [digest(code),expiresAt,req.user.userId,req.params.id]);
  if (!result.affectedRows) return res.status(409).json({error:'Active owner account required'});
  res.status(201).json({recoveryCode:code,expiresAt});
}));

router.post('/auth/recover',route(async(req,res)=>{
  const {code,password,username} = req.body || {};
  const invalid = () => res.status(400).json({error:'Invalid or expired recovery details'});
  if (typeof code !== 'string' || !/^[a-f0-9]{48}$/.test(code) || typeof username !== 'string' ||
      typeof password !== 'string' || password.length<8 || password.length>128) return invalid();
  const db = await pool.getConnection();
  try {
    await db.beginTransaction();
    const [[owner]] = await db.query(
      `SELECT u.user_id FROM owner_recovery r JOIN customers c ON c.customer_id=r.customer_id
       JOIN users u ON u.user_id=c.user_id AND u.user_id=r.user_id
       WHERE r.digest=? AND r.expires_at>UTC_TIMESTAMP() AND u.username=?
       AND c.is_active=1 AND u.is_active=1 AND u.role='CUSTOMER' FOR UPDATE`,[digest(code),username]);
    if (!owner) { await db.rollback(); return invalid(); }
    await db.query('UPDATE users SET password_hash=? WHERE user_id=?',[hashPassword(password),owner.user_id]);
    await db.query('DELETE FROM owner_recovery WHERE digest=?',[digest(code)]);
    await db.commit();
    res.json({reset:true});
  } catch(error) { await db.rollback(); throw error; }
  finally { db.release(); }
}));

router.post('/customer/deletion-request',requireAuth,requireRole('CUSTOMER'),route(async(req,res)=>{
  await pool.query('INSERT INTO deletion_requests(user_id,customer_id) VALUES (?,?) ON DUPLICATE KEY UPDATE requested_at=requested_at',
    [req.user.userId,req.user.customerId]);
  res.status(202).json({status:'requested'});
}));
module.exports = {monitor,limit,router};
