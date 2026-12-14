const config = require('./config/env');
const { createApp } = require('./app');

const app = createApp();
const server = app.listen(config.port, config.host, () => {
  console.log(
    `AutoCare Phase 1 API listening on http://${config.host}:${config.port}`
  );
});

process.on('SIGINT', () => {
  server.close(() => process.exit(0));
});

