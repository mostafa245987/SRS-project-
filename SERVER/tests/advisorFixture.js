const assert = require('node:assert/strict');
const { randomBytes, createHash } = require('node:crypto');
const { hashPassword } = require('../src/services/authService');
const pool = require('../src/db/pool');

// Compare full records (including last_login_at) without exposing account data.
async function audit() {
  const result = {};
  for (const table of ['users', 'employees', 'customers', 'vehicles', 'service_orders',
    'appointments', 'appointment_services', 'part_usage', 'spare_parts', 'service_types',
    'status_history', 'vehicle_mileage_history', 'notifications', 'notification_dedup_keys', 'audit_logs']) {
    const [rows] = await pool.query('SELECT * FROM ?? ORDER BY 1', [table]);
    result[table] = { count: rows.length, digest: createHash('sha256').update(JSON.stringify(rows)).digest('hex') };
  }
  return result;
}

async function fixture() {
  const [[db]] = await pool.query('SELECT DATABASE() AS name, @@port AS port');
  assert.match(db.name, /^autocare_qa_[0-9a-f]{12}$/);
  assert.equal(db.name, process.env.DB_NAME);
  assert.equal(db.port, Number(process.env.DB_PORT));
  assert.notEqual(db.port, 3306);
  const original = await audit();
  const tag = randomBytes(5).toString('hex');
  const password = randomBytes(16).toString('hex');
  const hash = hashPassword(password);
  const conn = await pool.getConnection();
  const ids = [];
  async function insert(sql, args) {
    return (await conn.query(sql, args))[0].insertId;
  }
  try {
    await conn.beginTransaction();
    const names = {};
    for (const role of ['SERVICE_ADVISOR', 'TECHNICIAN', 'CUSTOMER']) {
      const name = role[0] + tag;
      names[role] = name;
      ids.push(await insert('INSERT INTO users (username,email,password_hash,role,is_active) VALUES (?,?,?,?,1)',
        [name, name+'@example.invalid', hash, role]));
    }
    const employee = (i, role) => insert('INSERT INTO employees (user_id,full_name,employee_role,email,is_active) VALUES (?,?,?,?,1)',
      [ids[i], 'QA '+role, role, names[role]+'@example.invalid']);
    const advisor = await employee(0,'SERVICE_ADVISOR');
    const tech = await employee(1,'TECHNICIAN');
    const owner = 'QA Owner '+tag;
    const customer = await insert("INSERT INTO customers (user_id,full_name,phone,is_active) VALUES (?,?,'01000000000',1)", [ids[2],owner]);
    const vehicle = await insert("INSERT INTO vehicles (customer_id,plate_number,make,model,model_year,current_odometer_km,is_active) VALUES (?,?,'Honda','City',2024,12345,1)", [customer,'QA'+tag]);
    const part = await insert("INSERT INTO spare_parts (part_number,name,unit_price,quantity_in_stock,reorder_level) VALUES (?,'QA part',20,8,1)", ['QA'+tag]);
    const service = await insert('INSERT INTO service_types (name,standard_price) VALUES (?,100)', ['Inspection '+tag]);
    const appointment = await insert("INSERT INTO appointments (customer_id,vehicle_id,requested_datetime,problem_description,status,created_by) VALUES (?,?,UTC_TIMESTAMP()+INTERVAL 1 DAY,'QA dashboard rattle','BOOKED',?)",[customer,vehicle,ids[2]]);
    await insert('INSERT INTO appointment_services (appointment_id,service_type_id) VALUES (?,?)',[appointment,service]);
    await conn.commit();

    async function cleanup() {
      const c = await pool.getConnection();
      try {
        await c.beginTransaction();
        const run = (sql, args=[customer]) => c.query(sql,args);
        await run('DELETE d FROM notification_dedup_keys d JOIN notifications n ON d.notification_id=n.notification_id WHERE n.customer_id=?');
        await run('DELETE FROM notifications WHERE customer_id=?');
        for (const table of ['part_usage','status_history','vehicle_mileage_history']) {
          await run('DELETE FROM ?? WHERE service_order_id IN (SELECT service_order_id FROM service_orders WHERE customer_id=?)',[table,customer]);
        }
        await run('DELETE FROM service_orders WHERE customer_id=?');
        await run('DELETE FROM appointment_services WHERE appointment_id=?',[appointment]);
        await run('DELETE FROM appointments WHERE appointment_id=?',[appointment]);
        await run('DELETE FROM vehicles WHERE customer_id=?');
        await run('DELETE FROM customers WHERE customer_id=?');
        await run('DELETE FROM audit_logs WHERE user_id IN (?)',[ids]);
        await run('DELETE FROM employees WHERE user_id IN (?)',[ids]);
        await run('DELETE FROM users WHERE user_id IN (?)',[ids]);
        await run('DELETE FROM spare_parts WHERE part_id=?',[part]);
        await run('DELETE FROM service_types WHERE service_type_id=?',[service]);
        await c.commit();
      } catch(e) {
        await c.rollback();
        throw e;
      } finally { c.release(); }
      assert.deepEqual(await audit(),original);
      console.log('Protected rows unchanged:',original.users.count,'accounts including last_login_at,',original.service_orders.count,'orders. Fixture removed.');
    }
    return {names,password,owner,advisor,tech,customer,vehicle,part,appointment,cleanup};
  } catch(e) {
    await conn.rollback();
    throw new Error('Fixture setup failed: '+e.code);
  } finally { conn.release(); }
}

module.exports = { fixture };

