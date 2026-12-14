const test = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { spawnSync } = require('node:child_process');
const root = require('node:path').resolve(__dirname, '..');

function configCheck(overrides, checks = '') {
  const env = {
    ...process.env,
    NODE_ENV: 'production', VERCEL: '1', DB_HOST: 'mysql.example.invalid',
    DB_NAME: 'qa', DB_USER: 'api', DB_PASSWORD: randomBytes(32).toString('hex'),
    AUTH_SECRET: randomBytes(32).toString('hex'), DB_TLS: '', DB_POOL_LIMIT: '',
    ...overrides,
  };
  if (!overrides.DB_POOL_LIMIT) delete env.DB_POOL_LIMIT;
  return spawnSync(process.execPath, ['-e',
    "const config=require('./src/config/env');" + checks],
    {cwd:root,env,stdio:'ignore',timeout:10000,windowsHide:true}).status;
}

test('hosted module rejects missing settings, insecure TLS and privileged database users', () => {
  for (const overrides of [
    {AUTH_SECRET:''}, {AUTH_SECRET:'x'}, {DB_HOST:''}, {DB_NAME:''},
    {DB_USER:'root'}, {DB_USER:'avnadmin'}, {DB_PASSWORD:''}, {DB_TLS:'false'},
    {DB_HOST:'127.0.0.1'}, {DB_POOL_LIMIT:'100'}, {DB_PORT:'0'},
  ]) assert.equal(configCheck(overrides),1);
});

test('Vercel exports Express without listening and shares a bounded verified pool', () => {
  assert.equal(configCheck({}, `
    const assert=require('node:assert/strict');
    const app=require('./index');
    assert.equal(typeof app,'function');
    assert.equal(typeof app.use,'function');
    const pool=require('./src/db/pool');
    assert.equal(pool, require('./src/db/pool'));
    assert.equal(pool.pool.config.connectionLimit,3);
    assert.equal(config.db.ssl.rejectUnauthorized,true);
    assert.equal(config.db.ssl.verifyIdentity,true);
    pool.end();
  `),0);
});
