const express = require('express');
const pool = require('./db/pool');
const authRoutes = require('./routes/authRoutes');
const customerRoutes = require('./routes/customerRoutes');
const serviceOrderRoutes = require('./routes/serviceOrderRoutes');
const advisorRoutes = require('./routes/advisorRoutes');
const estimateRoutes = require('./routes/estimateRoutes');
const technicianWorkRoutes = require('./routes/technicianWorkRoutes');
const partsCompletionRoutes = require('./routes/partsCompletionRoutes');
const invoicingHandoverRoutes = require('./routes/invoicingHandoverRoutes');
const customerJourneyRoutes = require('./routes/customerJourneyRoutes');
const workshopOpsRoutes = require('./routes/workshopOpsRoutes');

function createApp(options) {
  const app = express();
  const launch = require('./launch');
  app.use(launch.monitor);
  // Chat is read-only, including rate limiting.
  require('./routes/symptomChat')(app, options);
  app.use(launch.limit);
  app.use(express.json());
  app.use('/api/v1', launch.router);

  app.get('/api/v1/health', async (_req, res) => {
    try {
      await pool.query('SELECT 1');
      return res.status(200).json({ status: 'ok', db: 'connected' });
    } catch {
      return res.status(503).json({ status: 'error', db: 'disconnected' });
    }
  });

  app.use('/api/v1/auth', authRoutes);
  app.use('/api/v1/customer', customerRoutes);
  app.use('/api/v1', advisorRoutes);
  app.use('/api/v1', estimateRoutes);
  app.use('/api/v1', technicianWorkRoutes);
  require('./routes/hostedDiagnosticsDemo')(app);
  if (options?.engineDemo) require('./routes/engineDiagnosticsDemo')(app, options.engineDemo);
  if (options?.obdDemo) require('./routes/engineDiagnosticsDemo')(app, options.obdDemo, undefined, true);
  app.use('/api/v1', partsCompletionRoutes);
  app.use('/api/v1', invoicingHandoverRoutes);
  app.use('/api/v1', customerJourneyRoutes);
  app.use('/api/v1', workshopOpsRoutes);
  app.use('/api/v1', serviceOrderRoutes);

  app.use((err, _req, res, _next) => {
    console.error('Unhandled API error');
    return res.status(500).json({ error: 'Internal server error' });
  });

  return app;
}

module.exports = { createApp };

