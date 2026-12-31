'use strict';

const { requireAuth, requireRole } = require('../middleware/auth');
const { getTechnicianOrderWork } = require('../services/technicianWorkService');
const { matchingFixture, validPrediction, validObdPrediction } = require('../services/engineDiagnosticsDemo');

module.exports = function mountEngineDiagnostics(app, demo, readOrder = getTechnicianOrderWork, obd = false) {
  const endpoint = '/api/v1/technician/orders/:id/' + (obd ? 'obd-diagnostics' : 'engine-diagnostics') + '/demo';
  let active = false;
  const fail = (res, status, code) => res.status(status).json({ error: code, code });
  const eligible = async (req, res) => {
    const id = Number(req.params.id);
    if (!Number.isSafeInteger(id) || id < 1) {
      fail(res, 400, 'INVALID_ORDER');
      return false;
    }
    const order = await readOrder(id, req.user);
    if (order.error) {
      fail(res, 403, 'ACCESS_DENIED');
      return false;
    }
    if (order.data.order.status !== 'IN_SERVICE') {
      fail(res, 409, 'DIAGNOSTICS_ORDER_NOT_ACTIVE');
      return false;
    }
    return true;
  };
  const boundary = (req, res, next) => {
    if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress)) {
      return fail(res, 404, 'NOT_FOUND');
    }
    res.set('Cache-Control', 'no-store');
    return next();
  };
  const guards = [boundary, requireAuth, requireRole('TECHNICIAN')];

  app.get(endpoint, ...guards, async (req, res) => {
    try {
      if (!(await eligible(req, res))) return;
      res.json({ ...demo.load(), fictionalOnly: true });
    } catch {
      fail(res, 503, 'DIAGNOSTICS_UNAVAILABLE');
    }
  });
  app.post(endpoint, ...guards, async (req, res) => {
    let started = false;
    try {
      if (!(await eligible(req, res))) return;
      const fixture = matchingFixture(demo.load(), req.body?.readings);
      if (!fixture) return fail(res, 422, 'FICTIONAL_SCAN_ONLY');
      if (active) return fail(res, 429, 'DIAGNOSTICS_BUSY');
      started = active = true;
      const output = await demo.predict(fixture.id);
      if (!(obd ? validObdPrediction(output) : validPrediction(output))) return fail(res, 503, 'DIAGNOSTICS_UNAVAILABLE');
      if (!(await eligible(req, res))) return;
      return res.json({
        ...(obd ? { codes: output.codes } : { classId: output.classId }),
        scores: output.scores, fictionalOnly: true
      });
    } catch {
      return fail(res, 503, 'DIAGNOSTICS_UNAVAILABLE');
    } finally {
      if (started) active = false;
    }
  });
};
