'use strict';

const { createHash } = require('node:crypto');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { gunzipSync } = require('node:zlib');

const asset = join(__dirname, '../model-demo');
const pins = {
  'engine-forest.json.gz':'b53ff8405e4d523fd776eb149a7a4a083d488cb6f4563b22b2927c2857eec054',
  'obd-forest.json.gz':'e993d8550f16e6de3a96f8d6ce32d8a190e83ffda357b0e2c17361a35230e082',
  'obd-fixtures.json':'db1ccf06f754d5d3baf4150deeeb6f9fd07dfdab5adc84cb72a18f50abe019f3',
};
// Engine bounds are observed dataset ranges. OBD bounds are loose demo-only
// limits on the exported model's input scales, not validated scanner ranges.
const ranges = {"engine":[[0.453,4.547],[0.382,4.048],[2.58,1537.118],[0.465,33.946],[1066.452,5013.402],[1.917,14.81],[5.187,20.043],[22.757,107.539],[0.421,10.132],[1.787,975.657],[8.649,15.129],[0.203,1.151],[0.695,1.149],[10.21,16.893]],"obd":[[0,100],[-60,300],[0,50],[0,9000],[0,250],[-60,300],[0,300],[0,50000],[0,30],[0,30],[-60,200]]};
const cache = new Map();
function data(file) {
  const raw = readFileSync(join(asset, file));
  if (createHash('sha256').update(raw).digest('hex') !== pins[file]) {
    throw new Error('Unverified demo artifact');
  }
  return JSON.parse(file.endsWith('.gz') ? gunzipSync(raw, {maxOutputLength: 8_000_000}) : raw);
}
function load(kind) {
  if (kind !== 'engine' && kind !== 'obd') throw new Error('Unknown model');
  if (!cache.has(kind)) cache.set(kind, kind === 'engine'
    ? data('engine-forest.json.gz')
    : {...data('obd-fixtures.json'), trees: data('obd-forest.json.gz')});
  return cache.get(kind);
}
function form(kind) {
  const { fields, fixtures } = load(kind);
  return { fields: fields.map((field,i)=>({...field,min:ranges[kind][i][0],max:ranges[kind][i][1]})), fixtures: fixtures.map(({id,readings})=>({id,readings})), fictionalOnly:true };
}
function predict(kind, readings) {
  const m = load(kind);
  if (!readings || Array.isArray(readings) || typeof readings !== 'object' ||
      Object.keys(readings).length !== m.fields.length) return null;
  if (!m.fields.every(({name},i)=> {
    const value = readings[name];
    const [min,max] = ranges[kind][i];
    return Object.hasOwn(readings,name) && Number.isFinite(value) && value >= min && value <= max;
  })) return null;
  const known = m.fixtures.find(({readings: fixture}) => m.fields.every(({name}) =>
    readings[name] === fixture[name]
  ));
  const x = m.fields.map(({name}) => Math.fround(readings[name]));
  let scores;
  if (kind === 'engine') {
    scores = m.base.map(Math.fround);
    for (const [label, t] of m.trees) {
      let i=0;
      while (Array.isArray(t[i])) {
        const [feature,cut,left,right]=t[i];
        i=x[feature]<Math.fround(cut)?left:right;
      }
      scores[label]=Math.fround(scores[label]+Math.fround(t[i]));
    }
    const max = Math.max(...scores);
    const exp = scores.map(value=>Math.exp(value-max));
    const sum = exp.reduce((a,b)=>a+b,0);
    scores=exp.map(v=>v/sum);
  } else {
    scores=m.codes.map(()=>0);
    for (const t of m.trees) {
      let i=0;
      while(t[i].length===4) {
        const [feature,cut,left,right]=t[i];
        i=x[feature]<=cut?left:right;
      }
      t[i].forEach((p,j)=>{scores[j]+=p});
    }
    scores=scores.map(p=>p/m.trees.length);
  }
  const expected=known ? (kind==='engine'?known.scores:known.expectedScores) : null;
  const tolerance = kind === 'engine' ? 0.000002 : 1e-9;
  if ((expected && scores.length!==expected.length) || scores.some((p,i)=>
    !Number.isFinite(p) || p<0 || p>1 || (expected && Math.abs(p-expected[i])>tolerance))) {
    throw new Error('Native demo parity check failed');
  }
  return kind==='engine'
    ? {classId:scores.indexOf(Math.max(...scores)),scores,fictionalOnly:true}
    : {codes:m.codes.slice(),scores,fictionalOnly:true};
}
module.exports={form,predict};
