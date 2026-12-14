// Vercel Express entry. The local listener stays in src/server.js.
const { createApp } = require('./src/app');
module.exports = createApp();
