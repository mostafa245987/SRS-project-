// Disposable MySQL process. Never takes an existing DSN or reads .env.
const assert = require('node:assert/strict');
const { spawn, spawnSync } = require('node:child_process');
const { randomBytes } = require('node:crypto');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const os = require('node:os');
const { once } = require('node:events');
const { setTimeout: sleep } = require('node:timers/promises');
const mysql = require('mysql2/promise');
const root = path.resolve(__dirname, '..');
const bin = process.env.MYSQL_BIN || 'C:/Program Files/MySQL/MySQL Server 8.0/bin';
const server = path.join(bin, 'mysqld.exe');
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'autocare-qa-'));
const data = path.join(temp, 'data');
const secret = () => randomBytes(32).toString('hex');
const admin = secret(), password = secret(), owner = secret();
let phase = 'bootstrap';

function run(file, args, options = {}) {
  const r = spawnSync(file, args, { cwd: temp, windowsHide: true, encoding: 'utf8',
    timeout: 120000, maxBuffer: 8 * 1024 * 1024, ...options });
  if (r.status !== 0) {
    console.error(r.stderr?.match(/ERROR \d+ .*?at line \d+/)?.[0] || r.error?.code || 'command failed');
    throw new Error();
  }
  return r.stdout;
}

async function main() {
  const probe = net.createServer();
  probe.listen(0, '127.0.0.1');
  await once(probe, 'listening');
  const port = probe.address().port;
  assert.notEqual(port, 3306);
  await new Promise(resolve => probe.close(resolve));
  phase = 'initialize isolated MySQL';
  const args = ['--no-defaults', '--datadir=' + data, '--skip-log-bin', '--console'];
  run(server, [...args, '--initialize-insecure']);
  phase = 'ephemeral TLS cert';
  run('openssl', ['req','-new','-newkey','rsa:2048','-nodes','-x509','-days','1',
    '-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1',
    '-keyout','tls.key','-out','tls.pem']);
  const ca = fs.readFileSync(path.join(temp,'tls.pem'), 'utf8');
  const init = path.join(temp, 'init.sql');
  fs.writeFileSync(init, "ALTER USER 'root'@'localhost' IDENTIFIED BY '" + admin + "';\n", { mode: 0o600 });
  const child = spawn(server, [...args, '--mysqlx=OFF', '--port=' + port,
    '--bind-address=127.0.0.1', '--require-secure-transport=ON',
    '--ssl-ca=' + path.join(temp,'tls.pem'), '--ssl-cert=' + path.join(temp,'tls.pem'),
    '--ssl-key=' + path.join(temp,'tls.key'), '--init-file=' + init,
    '--secure-file-priv=NULL', '--innodb-buffer-pool-size=64M'],
    { cwd: temp, stdio: 'ignore', windowsHide: true });
  const stopped = once(child, 'exit');
  let control;
  try {
    phase = 'connect to new TLS listener';
    for (let i=0; i<80; i++) {
      if (child.exitCode !== null) throw new Error();
      try {
        control = await mysql.createConnection({host:'127.0.0.1', port, user:'root',
          password:admin, ssl:{ca,rejectUnauthorized:true}, connectTimeout:2000});
        break;
      } catch (e) {
        if(i===79) throw e;
        await sleep(250);
      }
    }
    fs.unlinkSync(init);
    const [[meta]] = await control.query('SELECT @@datadir AS dir, @@port AS port, VERSION() AS version');
    assert.equal(path.resolve(meta.dir).toLowerCase(), data.toLowerCase());
    assert.equal(meta.port, port);
    console.log('Disposable MySQL', meta.version);
    const dump = fs.readFileSync(path.join(root,'../ERD/Car_Maintenance_Center_Final.sql'),'utf8');
    if (/^\s*(USE\s|(?:CREATE|DROP) DATABASE|INSERT INTO\s+.+VALUES|LOAD DATA|REPLACE INTO)/im.test(dump)) {
      throw new Error();
    }
    // Only remap machine-specific object owners in memory.
    const schema = dump.replace(/DEFINER\s*=\s*\x60[^\x60]*\x60@\x60[^\x60]*\x60/gi, 'DEFINER=CURRENT_USER');
    const dir = path.join(root,'db/migrations');
    const migrations = fs.readdirSync(dir).filter(f=>f.endsWith('.sql')).sort();
    assert.equal(migrations.length,3);
    await control.query("CREATE USER 'installer'@'localhost' IDENTIFIED BY ? REQUIRE SSL", [owner]);
    await control.query("CREATE USER 'qa'@'localhost' IDENTIFIED BY ? REQUIRE SSL", [password]);

    async function fresh(patched = false, restored) {
      phase = 'schema and migrations';
      const name = 'autocare_qa_' + randomBytes(6).toString('hex');
      await control.query('CREATE DATABASE ?? CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci',[name]);
      await control.query("GRANT ALL ON ??.* TO 'installer'@'localhost'",[name]);
      await control.query("GRANT SELECT,INSERT,UPDATE,DELETE,EXECUTE ON ??.* TO 'qa'@'localhost'",[name]);
      run(path.join(bin,'mysql.exe'), ['--no-defaults','--host=127.0.0.1','--protocol=TCP',
        '--port='+port,'--user=installer','--ssl-mode=VERIFY_CA','--ssl-ca='+path.join(temp,'tls.pem'),
        '--default-character-set=utf8mb4',name], {env:{...process.env,MYSQL_PWD:owner},
          input:restored || [schema,...migrations.map(f=>fs.readFileSync(path.join(dir,f),'utf8')),
            patched ? fs.readFileSync(path.join(root,'db/staging/003_part_issue_status.sql'),'utf8') : ''].join('\n')});
      return { ...process.env, NODE_ENV:'test', VERCEL:'', DB_HOST:'localhost',
        DB_PORT:String(port), DB_TLS:'true', DB_CA_PEM:ca, DB_USER:'qa', DB_PASSWORD:password,
        QA_PATCHED:patched?'yes':'no', DB_NAME:name, AUTH_SECRET:secret(), NODE_OPTIONS:'--dns-result-order=ipv4first' };
    }
    const files = fs.readdirSync(__dirname).filter(f=>f.endsWith('.test.js')).sort();
    let passed=0, failed=0;
    for(const file of files){
      const env = await fresh();
      phase = file;
      const r=spawnSync(process.execPath,['--test','--test-reporter=tap',path.join(__dirname,file)],
        {cwd:root, env, encoding:'utf8',windowsHide:true,timeout:120000,maxBuffer:8*1024*1024});
      const n=Number(r.stdout?.match(/^# pass (\d+)/m)?.[1]||0);
      const bad=Number(r.stdout?.match(/^# fail (\d+)/m)?.[1]||0);
      console.log(file, n, 'passed,',bad,'failed');
      if(r.status!==0||!n||bad){
        const codes = r.stdout?.match(/\b(?:ER_[A-Z_]+|ECONNREFUSED|ERR_[A-Z_]+|HANDSHAKE_SSL_ERROR)\b/g);
        console.log('Locations:',[...new Set(r.stdout?.match(/\w+\.test\.js:\d+:\d+|returned \d{3}|\b\d{3} !== \d{3}/g))]);
        console.log('Failure codes only:', [...new Set(codes)]);
        failed+=bad||1;
      }
      passed+=n;
    }
    console.log('Backend tests:',passed,'passed,',failed,'failed');
    for(const patched of [false,true]){
      const env = await fresh(patched);
      phase = patched ? 'staging correction 003' : 'original schema + migrations';
      console.log(phase);
      run(process.execPath,[path.join(__dirname,'verify-schema.cjs')],{env,cwd:root,stdio:'inherit'});
      if (patched) {
        phase='logical backup and rollback drill';
        const snapshot=run(path.join(bin,'mysqldump.exe'),['--no-defaults','--host=127.0.0.1',
          '--port='+port,'--user=installer','--ssl-mode=VERIFY_CA','--ssl-ca='+path.join(temp,'tls.pem'),
          '--no-tablespaces','--set-gtid-purged=OFF','--single-transaction','--triggers','--routines',env.DB_NAME],
          {env:{...process.env,MYSQL_PWD:owner}});
        assert.ok(snapshot.includes('sp_use_part'));
        const restored=await fresh(true,snapshot);
        phase='verify restore and switch back';
        for(const name of [restored.DB_NAME,env.DB_NAME]){
          await control.query('USE ??',[name]);
          const [[row]]=await control.query('SELECT count(*) n FROM service_orders');
          assert.equal(row.n,10000);
          assert.equal((await control.query('SELECT payment_status FROM invoices'))[0][0].payment_status,'PAID');
          if(name===restored.DB_NAME){
            await control.query("UPDATE payments SET payment_status='REFUNDED'");
            assert.equal((await control.query('SELECT payment_status FROM invoices'))[0][0].payment_status,'UNPAID');
          }
        }
        console.log('Backup, clone restore, restored trigger and switch back: PASS');
      }
    }
    if(failed)process.exitCode=1;
  } finally {
    if(control) {
      try {await control.query('SHUTDOWN');} catch {}
      control.destroy();
    }
    const timeout = setTimeout(()=>child.kill(),10000);
    await stopped;
    clearTimeout(timeout);
  }
}
main().catch(e=>{
  console.error(phase, e.code || 'failed');
  process.exitCode=1;
}).finally(()=>{
  if(path.dirname(temp)===os.tmpdir() && path.basename(temp).startsWith('autocare-qa-')){
    fs.rmSync(temp,{recursive:true,force:true,maxRetries:3});
  }
});
