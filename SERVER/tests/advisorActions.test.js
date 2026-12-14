const { before, after, it } = require('node:test');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const { createApp } = require('../src/app');
const pool = require('../src/db/pool');
const { fixture } = require('./advisorFixture');

let f, server;
const tokens = {};
async function post(path, body, role='SERVICE_ADVISOR') {
  const response = await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/'+path,{
    method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+tokens[role]},
    body:JSON.stringify(body),
  });
  return {status:response.status, data:await response.json()};
}
const check = (km, role, id=f.appointment) => post('appointments/'+id+'/checkin',{odometerInKm:km},role);
const cancel = (id, body, role) => post('service-orders/'+id+'/cancel',body,role);
async function order(status) {
  const [r] = await pool.query("INSERT INTO service_orders (customer_id,vehicle_id,advisor_id,reported_problem,odometer_in_km,status,estimate_approved) VALUES (?,?,?,'QA',12345,?,1)",[f.customer,f.vehicle,f.advisor,status]);
  return r.insertId;
}

before(async () => {
  f = await fixture();
  server = createApp().listen(0,'127.0.0.1');
  await once(server,'listening');
  for (const [role,username] of Object.entries(f.names)) {
    const res = await post('auth/login',{username,password:f.password});
    assert.equal(res.status,200);
    tokens[role]=res.data.token;
  }
});
after(async () => {
  if(server) await new Promise(resolve=>server.close(resolve));
  try { await f?.cleanup(); } finally { await pool.end(); }
});

for(const role of ['CUSTOMER','TECHNICIAN']) {
  it(role+' cannot check in or cancel, even for missing IDs',async()=>{
    const id=await order('PENDING');
    const denied={status:403,data:{error:'Access denied'}};
    for (const response of [await check(12345,role),await check(12345,role,0),
      await cancel(id,{reason:'QA'},role),await cancel(0,{},role)]) assert.deepEqual(response,denied);
  });
}

it('rejects regressing mileage',async()=>{
  const r=await check(12344);
  assert.equal(r.status,409);
  assert.equal(r.data.code,'MILEAGE_REGRESSION');
});
it('concurrent check-in creates exactly one pending order',async()=>{
  const results=await Promise.all([check(12346),check(12346)]);
  results.sort((a,b)=>a.status-b.status);
  assert.deepEqual(results.map(r=>r.status),[201,409]);
  assert.equal(results[1].data.code,'APPOINTMENT_ALREADY_CONVERTED');
  const [rows]=await pool.query('SELECT service_order_id,status,estimate_approved,odometer_in_km FROM service_orders WHERE appointment_id=?',[f.appointment]);
  assert.deepEqual(rows,[{service_order_id:results[0].data.serviceOrderId,status:'PENDING',estimate_approved:null,odometer_in_km:12346}]);
  const response=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/appointments',{headers:{Authorization:'Bearer '+tokens.SERVICE_ADVISOR}});
  const item=(await response.json()).appointments.find(a=>a.appointmentId===f.appointment);
  assert.equal(item.status,'ARRIVED');
  assert.equal(item.convertedServiceOrderId,rows[0].service_order_id);
});

for (const status of ['COMPLETED','DELIVERED','CANCELLED']) {
  it('rejects cancellation of '+status,async()=>{
    const r=await cancel(await order(status),{reason:'QA',customerApprovedCancellation:true,customerRefusedDelay:true});
    assert.equal(r.status,409);
    assert.equal(r.data.code,'INVALID_CANCELLATION_STATUS');
  });
}
for(const [status,flag,code] of [
  ['PENDING'],['IN_SERVICE','customerApprovedCancellation','CUSTOMER_APPROVAL_REQUIRED'],
  ['WAITING_FOR_PARTS','customerRefusedDelay','CUSTOMER_REFUSAL_REQUIRED'],
]) {
  it(status+' validates reason and explicit decisions, preserves used parts and stock',async()=>{
    const id=await order(status);
    const empty=await cancel(id,{reason:'  '});
    assert.equal(empty.status,400);
    assert.equal(empty.data.code,'CANCELLATION_REASON_REQUIRED');
    const body={reason:'QA cancellation'};
    if(flag) {
      const denied=await cancel(id,body);
      assert.equal(denied.status,409);
      assert.equal(denied.data.code,code);
      body[flag]=true;
      for(const state of ['USED','REQUESTED','AVAILABLE','UNAVAILABLE']) {
        await pool.query('INSERT INTO part_usage (service_order_id,part_id,requested_by,quantity_requested,quantity_used,unit_price_charged,status) VALUES (?,?,?,1,?,20,?)',[id,f.part,f.tech,Number(state==='USED'),state]);
      }
    }
    const result=await cancel(id,body);
    assert.equal(result.status,200);
    assert.equal(result.data.cancelledPartRequests,flag?3:0);
    assert.equal(result.data.preservedUsedParts,flag?1:0);
    const [parts]=await pool.query('SELECT status,quantity_used FROM part_usage WHERE service_order_id=? ORDER BY part_usage_id',[id]);
    if(flag) assert.deepEqual(parts.map(p=>[p.status,p.quantity_used]),[['USED',1],['CANCELLED',0],['CANCELLED',0],['CANCELLED',0]]);
    const [[stock]]=await pool.query('SELECT quantity_in_stock FROM spare_parts WHERE part_id=?',[f.part]);
    assert.equal(stock.quantity_in_stock,8);
    const [[history]]=await pool.query('SELECT old_status,new_status,reason FROM status_history WHERE service_order_id=?',[id]);
    assert.deepEqual(history,{old_status:status,new_status:'CANCELLED',reason:body.reason});
    const [[log]]=await pool.query("SELECT new_values FROM audit_logs WHERE entity_id=? AND action='ORDER_CANCELLED' AND user_id=(SELECT user_id FROM employees WHERE employee_id=?)",[String(id),f.advisor]);
    const values=typeof log.new_values==='string'?JSON.parse(log.new_values):log.new_values;
    assert.equal(values.customerApprovedCancellation,status==='IN_SERVICE');
    assert.equal(values.customerRefusedDelay,status==='WAITING_FOR_PARTS');
  });
}
