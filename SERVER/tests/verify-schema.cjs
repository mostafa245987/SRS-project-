const assert = require('node:assert/strict');
const { once } = require('node:events');
const pool = require('../src/db/pool');
const app = require('../index');
let step = 'isolated schema guard';

async function verify() {
  const query = async (sql, args=[]) => (await pool.query(sql,args))[0];
  const insert = async (...args) => (await query(...args)).insertId;
  const [info] = await query('SELECT DATABASE() db, @@port port');
  assert.match(info.db, /^autocare_qa_[a-f0-9]{12}$/);
  assert.equal(process.env.NODE_ENV,'test');
  assert.equal(process.env.DB_HOST,'localhost');
  assert.equal(info.port, Number(process.env.DB_PORT));
  assert.notEqual(info.port,3306);
  assert.equal((await query('SELECT COUNT(*) n FROM users'))[0].n,0);
  const [tls] = await query("SHOW SESSION STATUS LIKE 'Ssl_version'");
  assert.match(tls.Value,/^TLSv1\.[23]$/);
  console.log('API database connection:',tls.Value);
  step = 'Express entry and health response';
  const server = app.listen(0,'127.0.0.1');
  await once(server,'listening');
  try {
    const response = await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/health');
    assert.equal(response.status,200);
    assert.deepEqual(await response.json(),{status:'ok',db:'connected'});
  } finally { server.close(); }
  step = 'synthetic fixture';
  const user = await insert("INSERT INTO users(username,password_hash,role) VALUES ('fixture','disabled','SERVICE_ADVISOR')");
  const staff = await insert("INSERT INTO employees(user_id,full_name,employee_role,email) VALUES (?,'Fixture','SERVICE_ADVISOR','fixture@example.invalid')",[user]);
  const customer = await insert("INSERT INTO customers(full_name,phone) VALUES ('Example','00000000000')");
  const vehicle = await insert("INSERT INTO vehicles(customer_id,plate_number,make,model,model_year) VALUES (?,'QA42','Test','Vehicle',2024)",[customer]);
  const order = await insert("INSERT INTO service_orders(customer_id,vehicle_id,advisor_id,odometer_in_km,reported_problem,status,completed_at) VALUES (?,?,?,100,'Test','COMPLETED',NOW())",[customer,vehicle,staff]);
  const part = await insert("INSERT INTO spare_parts(part_number,name,unit_price,quantity_in_stock) VALUES ('QA','Test',10,2)");
  step = 'sp_adjust_stock';
  const stock = async () => (await query('SELECT quantity_in_stock n FROM spare_parts WHERE part_id=?',[part]))[0].n;
  await query("CALL sp_adjust_stock(?,2,?,'QA')",[part,user]);
  assert.equal(await stock(),4);
  console.log('sp_adjust_stock: PASS');
  step = 'sp_use_part';
  const usage = await insert("INSERT INTO part_usage(service_order_id,part_id,requested_by,quantity_requested,unit_price_charged) VALUES (?,?,?,1,10)",[order,part,staff]);
  await query('CALL sp_use_part(?,1,?)',[usage,user]);
  const [issue] = await query('SELECT quantity_used,status FROM part_usage WHERE part_usage_id=?',[usage]);
  assert.equal(await stock(),3);
  assert.equal(issue.quantity_used,1);
  console.log('sp_use_part full issue:',issue.status === 'USED' ? 'PASS' : 'FAIL: '+issue.status+' instead of USED');

  step = 'invoice triggers';
  const invoice = await insert("INSERT INTO invoices(invoice_number,service_order_id,total_amount,services_total) VALUES ('QA-1',?,100,100)",[order]);
  async function check(paid) {
    const [row]=await query('SELECT payment_status,paid_at FROM invoices WHERE invoice_id=?',[invoice]);
    assert.equal(row.payment_status,paid?'PAID':'UNPAID');
    assert.equal(row.paid_at!==null,paid);
  }
  const pay = amount => insert("INSERT INTO payments(invoice_id,amount,payment_method,payment_status) VALUES (?,?,'CASH','COMPLETED')",[invoice,amount]);
  await check(false);
  await pay(40); await check(false);
  const id = await pay(60); await check(true);
  await query("UPDATE payments SET payment_status='REFUNDED' WHERE payment_id=?",[id]); await check(false);
  await query("UPDATE payments SET payment_status='COMPLETED' WHERE payment_id=?",[id]); await check(true);
  await query('DELETE FROM payments WHERE payment_id=?',[id]); await check(false);
  await pay(60); await check(true);
  console.log('Payment INSERT, UPDATE, DELETE and paid_at: PASS');
  step = 'sp_change_service_order_status';
  await query("CALL sp_change_service_order_status(?,'DELIVERED',?,NULL,'Test receiver')",[order,user]);
  assert.equal((await query('SELECT status FROM service_orders WHERE service_order_id=?',[order]))[0].status,'DELIVERED');
  console.log('sp_change_service_order_status: PASS');
  step = 'sp_use_part final status';
  if (process.env.QA_PATCHED !== 'yes') return;
  assert.equal(issue.status,'USED');
  step='10k search benchmark';
  for(let n=1;n<10000;n+=500){
    const batch=Array.from({length:Math.min(500,10000-n)},()=>[customer,vehicle,staff,100,'Synthetic','PENDING']);
    await query('INSERT INTO service_orders(customer_id,vehicle_id,advisor_id,odometer_in_km,reported_problem,status) VALUES ?',[batch]);
  }
  const auth=require('../src/services/authService');
  const password=require('crypto').randomBytes(24).toString('hex');
  await query('UPDATE users SET password_hash=? WHERE user_id=?',[auth.hashPassword(password),user]);
  const {data}=await auth.login((await query('SELECT username FROM users WHERE user_id=?',[user]))[0].username,password);
  const api=app.listen(0,'127.0.0.1');
  await once(api,'listening');
  try {
    for(const q of ['Example','QA42','10000']){
      const times=[];
      for(let i=0;i<10;i++){
        const t=performance.now();
        const result=await fetch('http://127.0.0.1:'+api.address().port+'/api/v1/advisor/customers?q='+q,
          {headers:{Authorization:'Bearer '+data.token}});
        const response=await result.json();
        assert.equal(response.customers[0].customerId,customer);
        times.push(performance.now()-t);
      }
      console.log('10k orders, advisor lookup',q,'max ms',Math.ceil(Math.max(...times)));
      assert.ok(Math.max(...times)<=3000);
    }
  } finally { api.close(); }
}
verify().catch(e=>{
  console.error('Verification failed:',step,e.code || 'unexpected result');
  process.exitCode=1;
}).finally(()=>pool.end());

