const {before, after, it} = require('node:test');
const assert = require('node:assert/strict');
const {randomBytes} = require('node:crypto');
const {once} = require('node:events');
const {createApp} = require('../src/app');
const {hashPassword} = require('../src/services/authService');
const pool = require('../src/db/pool');

// Run separately on a fresh schema, never against the shared development DB.
const secret = () => randomBytes(24).toString('hex');
const tag = randomBytes(5).toString('hex');
const people = {};
let server, customer, vehicle, partId, serviceId, tracked = false;
const query = async (sql, params=[]) => (await pool.query(sql,params))[0];
const insert = async (...args) => (await query(...args)).insertId;

async function call(who, method, path, body, expected=200) {
  const response = await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/'+path,{
    method, headers:{'Content-Type':'application/json',Authorization:'Bearer '+people[who]?.token},
    body:JSON.stringify(body),
  });
  assert.equal(response.status,expected,method+' '+path+' returned '+response.status);
  return response.json();
}
const admin = (method,path,body,status) => call('admin',method,'admin/'+path,body,status);
async function staff(name,role){
  const username = name+tag, password=secret(), email=username+'@example.invalid';
  const id = await insert('INSERT INTO users(username,email,password_hash,role,is_active) VALUES (?,?,?,?,1)',[username,email,hashPassword(password),role]);
  const ref = role==='CUSTOMER'
    ? await insert("INSERT INTO customers(user_id,full_name,phone) VALUES (?,?,'01000000000')",[id,username])
    : await insert('INSERT INTO employees(user_id,full_name,employee_role,email) VALUES (?,?,?,?)',[id,username,role,email]);
  const {token} = await call(null,'POST','auth/login',{username,password});
  people[name]={id,ref,token};
}
it('owner recovery, revocation, deletion isolation and hosted restrictions', async()=>{
  const path='advisor/customers/'+people.other.ref+'/recovery';
  await call('owner','POST',path,{},403);
  await call('tech','POST',path,{},403);
  const issue=async()=> (await call('advisor','POST',path,{},201)).recoveryCode;
  const username='other'+tag,password=secret();
  const reset=(code,status)=>call(null,'POST','auth/recover',{username,password,code},status);
  const expired=await issue();
  await query('UPDATE owner_recovery SET expires_at=UTC_TIMESTAMP()-INTERVAL 1 DAY');
  await reset(expired,400);
  const old=await issue(),code=await issue();
  await reset(old,400);
  await reset(code,200);
  await reset(code,400);
  await call('other','GET','customer/vehicles',undefined,401);
  people.other.token=(await call(null,'POST','auth/login',{username,password})).token;
  await call('advisor','POST','customer/deletion-request',{},403);
  for(let i=0;i<2;i++)await call('other','POST','customer/deletion-request',{customerId:people.owner.ref},202);
  const requests=await query('SELECT customer_id FROM deletion_requests');
  assert.deepEqual(requests.map(r=>r.customer_id),[people.other.ref]);
  const config=require('../src/config/env');
  config.hosted=true;
  try {
    await call('advisor','POST','service-orders/1/invoice/payments',{},403);
    for(let i=0;i<11;i++)await call(null,'POST','auth/login',{},i<10?400:429);
  } finally { config.hosted=false; }
});
async function pending(){
  return insert("INSERT INTO service_orders(customer_id,vehicle_id,advisor_id,odometer_in_km,reported_problem,inspection_findings,diagnostic_notes,status) VALUES (?,?,?,1000,'Noise','PRIVATE_FINDING','PRIVATE_DIAGNOSTIC','PENDING')",[customer,vehicle,people.advisor.ref]);
}

async function gate(){
  const [[row]]=await pool.query('SELECT DATABASE() db, @@port port');
  assert.match(row.db,/^autocare_qa_[0-9a-f]{12}$/);
  assert.equal(row.db,process.env.DB_NAME);
  assert.equal(row.port,Number(process.env.DB_PORT));
  assert.notEqual(row.port,3306);
}

before(async()=>{
  await gate();
  assert.equal((await query('SELECT COUNT(*) n FROM users'))[0].n,0);
  server=createApp().listen(0,'127.0.0.1');
  await once(server,'listening');
  tracked=true;
  for(const [name,role] of Object.entries({admin:'ADMIN',advisor:'SERVICE_ADVISOR',tech:'TECHNICIAN',owner:'CUSTOMER',other:'CUSTOMER'})) await staff(name,role);
  customer=people.owner.ref;
  vehicle=await insert("INSERT INTO vehicles(customer_id,plate_number,make,model,model_year,current_odometer_km) VALUES (?,?,'Honda','City',2022,5000)",[customer,tag]);
});
after(async()=>{
  if(server) await new Promise(resolve=>server.close(resolve));
  try{
    if(!tracked)return;
    await gate();
    const users=(await query('SELECT user_id FROM users WHERE RIGHT(username,10)=?',[tag])).map(x=>x.user_id);
    if(!users.length)return;
    const orders='SELECT service_order_id FROM service_orders WHERE customer_id=?';
    await query('DELETE d FROM notification_dedup_keys d JOIN notifications n ON n.notification_id=d.notification_id JOIN customers c ON c.customer_id=n.customer_id WHERE c.user_id IN (?)',[users]);
    await query('DELETE FROM notifications WHERE customer_id IN (SELECT customer_id FROM customers WHERE user_id IN (?))',[users]);
    for(const table of ['invoices','estimate_decisions','estimate_revisions','part_usage','service_order_items','technician_assignments','status_history']){
      await query('DELETE FROM ?? WHERE service_order_id IN ('+orders+')',[table,customer??0]);
    }
    await query('DELETE FROM service_orders WHERE customer_id=?',[customer??0]);
    await query('DELETE FROM vehicles WHERE vehicle_id=?',[vehicle??0]);
    await query('DELETE FROM customers WHERE user_id IN (?)',[users]);
    await query('DELETE FROM audit_logs WHERE user_id IN (?)',[users]);
    await query('DELETE FROM stock_movements WHERE part_id=?',[partId??0]);
    await query('DELETE FROM employees WHERE user_id IN (?)',[users]);
    await query('DELETE FROM users WHERE user_id IN (?)',[users]);
    await query('DELETE FROM spare_parts WHERE part_number=?',['QA'+tag.toUpperCase()]);
    await query('DELETE FROM service_types WHERE RIGHT(name,10)=?',[tag]);
    assert.equal((await query('SELECT COUNT(*) n FROM users'))[0].n,0);
  }finally{await pool.end();}
});

for(const actor of ['advisor','tech','owner']){
  it('FR17 denies all directory operations for '+actor,async()=>{
    for(const path of ['employees','service-types','parts']){
      for(const method of ['GET','POST','PATCH']){
        assert.deepEqual(await call(actor,method,'admin/'+path+(method==='PATCH'?'/999999':''),method==='GET'?undefined:{},403),{error:'Access denied'});
      }
    }
  });
}
it('FR17 employee provisioning, validation, role synchronization and historical references',async()=>{
  const input={username:'staff'+tag,password:secret(),fullName:'Mock staff',email:'staff'+tag+'@example.invalid',role:'TECHNICIAN'};
  await admin('POST','employees',{...input,role:'CUSTOMER'},400);
  const {employee}=await admin('POST','employees',input,201);
  await admin('POST','employees',{...input,password:secret()},409);
  const id=employee.employeeId;
  await admin('PATCH','employees/'+id,{role:'SERVICE_ADVISOR',fullName:'New name'});
  const order=await pending();
  await query('UPDATE service_orders SET advisor_id=? WHERE service_order_id=?',[id,order]);
  await admin('PATCH','employees/'+id,{isActive:false});
  const row=(await admin('GET','employees')).employees.find(e=>e.employeeId===id);
  assert.equal(row.fullName,'New name');
  assert.equal(row.role,'SERVICE_ADVISOR');
  assert.equal(row.isActive,false);
  assert(!('password' in row || 'passwordHash' in row));
  assert.deepEqual(await query('SELECT role,is_active FROM users WHERE user_id=?',[employee.userId]),[{role:'SERVICE_ADVISOR',is_active:0}]);
  assert.equal((await query('SELECT advisor_id FROM service_orders WHERE service_order_id=?',[order]))[0].advisor_id,id);
});

async function estimate(id,service,price='19.99'){
  const {estimate}=await call('advisor','PUT','service-orders/'+id+'/estimate',{expectedVersionNumber:0,items:[
    {lineType:'SERVICE',serviceTypeId:service,quantity:'1',unitPrice:price},
    {lineType:'PART',description:'Mock filter',quantity:'1',unitPrice:'0.11'},
  ]});
  return estimate;
}

it('FR17 catalog validation, exact prices, stock and immutable estimate/invoice totals',async()=>{
  const s={name:'Oil '+tag,standardPrice:'19.99',intervalKm:3000};
  const p={name:'Filter',partNumber:'QA'+tag,unitPrice:'0.11',reorderLevel:4};
  await admin('POST','service-types',{...s,standardPrice:'12.345'},400);
  await admin('POST','parts',{...p,reorderLevel:-1},400);
  await admin('POST','parts',{...p,unitPrice:'10000000000.00'},400);
  serviceId=(await admin('POST','service-types',s,201)).serviceType.serviceTypeId;
  const created=(await admin('POST','parts',p,201)).part;
  partId=created.partId;
  assert.equal(created.quantityInStock,0);
  await call('admin','POST','advisor/parts/'+partId+'/restock',{quantity:8},403);
  await call('advisor','POST','advisor/parts/'+partId+'/restock',{quantity:8});
  await admin('POST','parts',p,409);
  const id=await pending();
  assert.equal((await estimate(id,serviceId)).total,'20.10');
  await query("UPDATE service_order_items SET work_status='DONE', work_notes='PRIVATE_WORK' WHERE service_order_id=?",[id]);
  await query("INSERT INTO part_usage(service_order_id,part_id,requested_by,quantity_requested,quantity_used,unit_price_charged,status) VALUES (?,?,?,1,1,0.11,'USED')",[id,partId,people.tech.ref]);
  await query("UPDATE service_orders SET status='COMPLETED',completed_at=UTC_TIMESTAMP(),final_cost=20.10 WHERE service_order_id=?",[id]);
  await call('advisor','POST','service-orders/'+id+'/invoice',{},201);
  const snapshot=()=>query('SELECT so.estimated_cost,so.final_cost,er.total_cents,er.items_snapshot,i.services_total,i.parts_total,i.total_amount FROM service_orders so JOIN estimate_revisions er USING(service_order_id) JOIN invoices i USING(service_order_id) WHERE so.service_order_id=?',[id]);
  const old=await snapshot();
  assert.equal(old[0].total_amount,'20.10');
  assert.equal(Number(old[0].total_cents),2010);
  await admin('PATCH','service-types/'+serviceId,{...s,standardPrice:'9999999999.99',isActive:false});
  await admin('PATCH','parts/'+partId,{...p,unitPrice:'77.01',reorderLevel:6,quantityInStock:999,isActive:false});
  const saved=(await admin('GET','parts')).parts.find(x=>x.partId===partId);
  assert.deepEqual([saved.unitPrice,saved.quantityInStock,saved.reorderLevel,saved.isActive],['77.01',8,6,false]);
  const service=(await admin('GET','service-types')).serviceTypes.find(x=>x.serviceTypeId===serviceId);
  assert.deepEqual([service.standardPrice,service.isActive],['9999999999.99',false]);
  assert.deepEqual(await snapshot(),old);
});

async function notifications(id,type){
  const mine=(await call('owner','GET','customer/notifications')).notifications;
  const other=(await call('other','GET','customer/notifications')).notifications;
  assert.equal(other.length,0);
  assert.doesNotMatch(JSON.stringify(mine),/PRIVATE_/);
  return mine.filter(x=>x.serviceOrderId===id&&x.notificationType===type);
}
it('FR12 cancellation and retry notify exactly the owner once',async()=>{
  const id=await pending();
  for(const status of [200,409])await call('advisor','POST','service-orders/'+id+'/cancel',{reason:'PRIVATE_REASON'},status);
  assert.equal((await notifications(id,'STATUS_CHANGED')).length,1);
});
it('FR12 real pickup ETA change and retry notify exactly the owner once',async()=>{
  const id=await pending(),estimatedCompletion='2030-05-02T15:00:00.000Z';
  for(let i=0;i<2;i++) {
    const result=await call('advisor','PATCH','service-orders/'+id+'/estimated-completion',{estimatedCompletion});
    assert.equal(result.estimatedCompletion,estimatedCompletion);
  }
  assert.equal((await notifications(id,'ESTIMATED_DATE_CHANGED')).length,1);
  for (const value of ['2030-05-03T15:00:00.000Z',estimatedCompletion]) {
    await Promise.all([1,2].map(()=>call('advisor','PATCH','service-orders/'+id+'/estimated-completion',{estimatedCompletion:value})));
  }
  assert.equal((await notifications(id,'ESTIMATED_DATE_CHANGED')).length,3);
});
it('FR12 assigned technician start and retry notify exactly the owner once',async()=>{
  const id=await pending();
  const service=(await admin('POST','service-types',{name:'Start '+tag,standardPrice:'19.99'},201)).serviceType;
  const {versionHash,versionNumber}=await estimate(id,service.serviceTypeId);
  const path='service-orders/'+id;
  await call('owner','POST',path+'/estimate/decision',{versionHash,versionNumber,decision:'APPROVED'});
  await call('advisor','PUT',path+'/assignment',{technicianId:people.tech.ref});
  for(const status of [200,409]) await call('tech','PATCH',path+'/status',{newStatus:'IN_SERVICE'},status);
  assert.equal((await notifications(id,'STATUS_CHANGED')).length,1);
});
it('FR18 day and mileage rules notify only due owner once per rule',async()=>{
  await gate();
  const id=await pending();
  await query("UPDATE service_orders SET status='COMPLETED',received_at=UTC_TIMESTAMP()-INTERVAL 13 DAY,completed_at=UTC_TIMESTAMP()-INTERVAL 12 DAY WHERE service_order_id=?",[id]);
  for(const [name,rules] of [['Days',{intervalDays:10}],['Distance',{intervalKm:3000}],['Later',{intervalKm:9999,intervalDays:90}]]){
    const {serviceType}=await admin('POST','service-types',{name:name+tag,standardPrice:'1.00',...rules},201);
    await query("INSERT INTO service_order_items(service_order_id,service_type_id,quantity,price_charged,work_status) VALUES (?,?,1,1,'DONE')",[id,serviceType.serviceTypeId]);
  }
  for(const first of [true,false]){
    const {reminders}=await admin('POST','reminders/evaluate',{});
    const due=reminders.filter(x=>x.vehicleId===vehicle);
    assert.equal(due.length,2);
    assert(due.every(x=>x.customerId===customer&&x.notificationCreated===first));
    assert(due.some(x=>x.dueByDate&&!x.dueByKm&&x.serviceName==='Days'+tag));
    assert(due.some(x=>x.dueByKm&&!x.dueByDate&&x.serviceName==='Distance'+tag));
    assert.equal((await notifications(null,'SERVICE_REMINDER')).length,2);
  }
});

