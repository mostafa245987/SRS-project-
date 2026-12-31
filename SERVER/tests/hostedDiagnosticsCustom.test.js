'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');
const demo = require('../src/services/hostedDiagnosticsDemo');

for (const kind of ['engine', 'obd']) {
  const {fields, fixtures} = demo.form(kind);
  test(kind + ' accepts custom fictional readings and preserves fixture parity', () => {
    for (const fixture of fixtures) {
      assert.equal(demo.predict(kind, fixture.readings).fictionalOnly, true);
    }
    for (const fraction of [0.15, 0.38, 0.61, 0.87]) {
      const readings = Object.fromEntries(fields.map((f,i) =>
        [f.name, f.min + (f.max-f.min) * ((fraction + i*0.09) % 1)]));
      assert.ok(!fixtures.some(f => fields.every(({name}) => readings[name] === f.readings[name])));
      const result = demo.predict(kind, readings);
      assert.equal(result.fictionalOnly, true);
      assert.equal(result.scores.length, kind === 'engine' ? 4 : 14);
      assert.ok(result.scores.every(s => Number.isFinite(s) && s >= 0 && s <= 1));
    }
  });

  test(kind + ' rejects malformed and out-of-bounds inputs', () => {
    const readings = fixtures[0].readings;
    const f = fields[0];
    for (const value of [f.min-1, f.max+1, NaN, Infinity, '3', null]) {
      assert.equal(demo.predict(kind, {...readings,[f.name]:value}), null);
    }
    const missing = {...readings};
    delete missing[f.name];
    assert.equal(demo.predict(kind, missing), null);
    assert.equal(demo.predict(kind, {...readings,unexpected:1}), null);
  });
}
