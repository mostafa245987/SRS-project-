const express = require('express');
const pool = require('../db/pool');
const {requireAuth,requireRole} = require('../middleware/auth');
const chat = require('../services/symptomChat');

const message = s => typeof s === 'string' && s.trim() && s.length <= 1000;
function valid(b) {
  return b && message(b.message) && ['ar','en'].includes(b.language) &&
    (b.vehicleId == null || (Number.isSafeInteger(b.vehicleId) && b.vehicleId>0)) &&
    (b.urgentLocked === undefined || typeof b.urgentLocked==='boolean') &&
    (b.history === undefined || (Array.isArray(b.history) && b.history.length<=32 &&
      b.history.every(t=>t && Object.keys(t).length===2 &&
        ['user','assistant'].includes(t.role) && message(t.content))));
}
module.exports = function mount(app,{gemini=chat.gemini, timeoutMs=10000}={}) {
  const counts = new Map();
  let window = 0;
  app.post('/api/v1/ai/symptom-chat', requireAuth, requireRole('CUSTOMER'),
    express.json({limit:'96kb'}), async (req,res)=>{
      const fail = status=>res.status(status).json({error:({
        400:'Invalid request',403:'Access denied',429:'Try again later',503:'Symptom chat unavailable'
      })[status]});
      const b=req.body;
      if(!valid(b)) return fail(400);
      const {language,vehicleId,history=[]}=b;
      const messages=history.filter(t=>t.role==='user').map(t=>t.content).concat(b.message);
      const urgent=b.urgentLocked || chat.urgent(messages.join(' '));
      const minute=Math.floor(Date.now()/60000);
      if(minute!==window){counts.clear();window=minute;}
      const id=req.user.userId;
      const hits=counts.get(id)||0;
      if(hits>=12 && !urgent) {
        res.set('Retry-After','60');
        return fail(429);
      }
      counts.set(id,hits+1);
      let timer;
      try {
        let vehicle=null;
        if(vehicleId!=null){
          const [[row]]=await pool.query(
            'SELECT make,model,model_year AS year,current_odometer_km AS current_mileage FROM vehicles WHERE vehicle_id=? AND customer_id=? AND is_active=1',
            [vehicleId,req.user.customerId]);
          if(!row) return fail(403);
          vehicle=chat.context(row);
        }
        if(urgent) return res.json(chat.warning(language));
        // Fail closed for real customer traffic until a named pilot is enabled.
        if(!chat.allowsHostedChat(process.env, req.user.customerId)) return fail(503);
        if(gemini===chat.gemini && !process.env.GEMINI_API_KEY?.trim()) return fail(503);
        const symptoms=messages.slice(-10).map(chat.scrub);
        if(!symptoms.at(-1)) return fail(400);
        const controller=new AbortController();
        const timeout=new Promise((_,reject)=>{
          timer=setTimeout(()=>{controller.abort();reject(Error());},timeoutMs);
        });
        const raw=await Promise.race([gemini({language,vehicle,symptoms},controller.signal),timeout]);
        return res.json(chat.validate(raw,language));
      } catch {
        return fail(503);
      } finally { clearTimeout(timer); }
    }, (err,req,res,next)=>{
      if(err.type==='entity.parse.failed'||err.type==='entity.too.large'){
        return res.status(400).json({error:'Invalid request'});
      }
      return next(err);
    });
};
