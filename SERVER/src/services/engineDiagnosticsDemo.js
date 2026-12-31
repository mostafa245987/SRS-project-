'use strict';

const { execFile } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const MANIFEST_SHA = 'b16de99ed568f1695ddbc32d855184720275ea3704d816d832e62e02dc451887';
const OBD_MANIFEST_SHA = '79adb778f78c4b09a9ebc495ca5965f307ddb468b2c78812b61fd77ea9a60d3e';
const OBD_CODES = ['P0000','P0562','P0113','P0102','P0403','P0404','P2562',
  'P0234','P2015','P2009','P0107','P0069','P0089','P0406'];
const LOOPBACK = new Set(['127.0.0.1', '::1', 'localhost']);
const IDS = ['fictional_01', 'fictional_02'];

function enabled(config, env) {
  return env.ENGINE_DIAGNOSTICS_DEMO === 'true' &&
    !config.hosted && !env.RAILWAY_ENVIRONMENT_ID &&
    !env.RAILWAY_PROJECT_ID && !env.VERCEL && env.NODE_ENV !== 'production' &&
    LOOPBACK.has(config.host) && LOOPBACK.has(config.db.host);
}

function fromEnvironment(config, env = process.env, obd = false) {
  if (!enabled(config, env)) return undefined;
  const python = env.ENGINE_DIAGNOSTICS_PYTHON;
  const bundle = path.resolve(__dirname, obd ? '../../../Track2-OBD-Demo' : '../../../Track2-Manifest-Draft');
  return {
    load() {
      const raw = fs.readFileSync(path.join(bundle, obd ? 'obd_manifest.json' : 'model_manifest.draft.json'));
      if (createHash('sha256').update(raw).digest('hex') !== (obd ? OBD_MANIFEST_SHA : MANIFEST_SHA)) {
        throw new Error('Unexpected demo manifest');
      }
      const parsed = JSON.parse(raw);
      if (obd) return {
        fields: parsed.fields,
        fixtures: parsed.fixtures.map(({ id, readings }) => ({ id, readings })),
      };
      const spec = parsed.model;
      return {
        fields: spec.features.map(f => ({ name: f.name, unit: f.unit })),
        fixtures: IDS.map(id => {
          const row = spec.fictional_verification_vectors.find(f => f.id === id);
          if (row?.is_fictional !== true) throw new Error('Invalid fixture');
          return { id, readings: row.input };
        }),
      };
    },
    predict(id) {
      if (!IDS.includes(id) || !python || !path.isAbsolute(python)) {
        return Promise.reject(new Error('Native demo not configured'));
      }
      // No DB or API secrets are passed to the worker. Never use a shell.
      const workerEnv = Object.fromEntries(
        Object.entries(env).filter(([key]) =>
          ['SYSTEMROOT', 'SYSTEMDRIVE', 'WINDIR', 'TEMP', 'TMP'].includes(key.toUpperCase()))
      );
      return new Promise((resolve, reject) => {
        execFile(python, ['-I', '-B', path.join(bundle, 'predict_fixture.py'), id], {
          cwd: bundle, windowsHide: true, env: workerEnv, timeout: 8000, maxBuffer: 8192,
        }, (error, stdout) => {
          if (error) return reject(new Error('Native demo failed'));
          try { resolve(JSON.parse(stdout)); }
          catch { reject(new Error('Invalid native response')); }
        });
      });
    },
  };
}

function matchingFixture(spec, values) {
  if (!values || typeof values !== 'object' || Array.isArray(values) ||
      Object.keys(values).length !== spec.fields.length ||
      !spec.fields.every(({name}) => Object.hasOwn(values, name) && Number.isFinite(values[name]))) {
    return null;
  }
  return spec.fixtures.find(f => spec.fields.every(({name}) => f.readings[name] === values[name])) ?? null;
}

function validPrediction(value) {
  return value && Number.isInteger(value.classId) && value.classId >= 0 && value.classId <= 3 &&
    Array.isArray(value.scores) && value.scores.length === 4 &&
    value.scores.every(score => Number.isFinite(score) && score >= 0 && score <= 1) &&
    Math.abs(value.scores.reduce((sum, score) => sum + score, 0) - 1) <= 1e-5 &&
    value.scores.every(score => value.scores[value.classId] >= score);
}

function validObdPrediction(value) {
  return value && Array.isArray(value.codes) && value.codes.length === OBD_CODES.length &&
    OBD_CODES.every((code, i) => value.codes[i] === code) &&
    Array.isArray(value.scores) && value.scores.length === OBD_CODES.length &&
    value.scores.every(score => Number.isFinite(score) && score >= 0 && score <= 1);
}
module.exports = { fromEnvironment, enabled, matchingFixture, validPrediction, validObdPrediction };
