const mysql = require('mysql2/promise');
const { db } = require('../config/env');

// One pool per Node worker, shared by the API and all requests on a warm instance.
module.exports = mysql.createPool({
  ...db,
  waitForConnections: true,
  queueLimit: 50,
  connectTimeout: 10000,
  enableKeepAlive: true,
  maxIdle: Math.max(1, db.connectionLimit - 1),
  idleTimeout: 15000,
  namedPlaceholders: false,
  timezone: 'Z',
});
