'use strict';

const { requireAuth, requireRole } = require('../middleware/auth');
const demo = require('../services/hostedDiagnosticsDemo');
module.exports = function mountHostedDiagnosticsDemo(app) {
  if (process.env.TECH_MODEL_DEMO_ENABLED !== 'true') return;
  const path='/api/v1/technician/diagnostics-demo/:kind';
  const guards=[requireAuth,requireRole('TECHNICIAN')];
  const error=(res,status,code)=>res.status(status).json({error:code,code});
  const invoke=(run)=>(req,res)=>{
    res.set('Cache-Control','no-store');
    if (!['engine','obd'].includes(req.params.kind)) return error(res,404,'NOT_FOUND');
    try {
      const result=run(req.params.kind,req);
      return result ? res.json(result) : error(res,422,'FICTIONAL_SCAN_ONLY');
    } catch {
      return error(res,503,'DIAGNOSTICS_UNAVAILABLE');
    }
  };
  app.get(path,...guards,invoke(kind=>demo.form(kind)));
  app.post(path,...guards,invoke((kind,req)=>{
    if (!req.body || Object.keys(req.body).length !== 1) return null;
    return demo.predict(kind,req.body.readings);
  }));
};
