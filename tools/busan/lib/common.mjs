// Shared helpers for the Busan map-pack tools. Plain node, no dependencies.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

export const TOOL_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

export function findRepoRoot() {
  let d = TOOL_DIR;
  for (;;) {
    if (fs.existsSync(path.join(d, 'project.godot'))) return d;
    const up = path.dirname(d);
    if (up === d) throw new Error('project.godot not found above ' + TOOL_DIR);
    d = up;
  }
}

export function parseArgs(argv) {
  const out = {};
  for (const a of argv) {
    const m = /^--([^=]+)(?:=(.*))?$/.exec(a);
    if (m) out[m[1]] = m[2] === undefined ? true : m[2];
  }
  return out;
}

export function resolveDataDir(args) {
  const root = findRepoRoot();
  const d = args.data || process.env.BUSAN_DATA_DIR || path.resolve(root, '..', 'Project-ZSS-downloads', 'busan');
  return path.resolve(d);
}

export function loadConfig() {
  return JSON.parse(fs.readFileSync(path.join(TOOL_DIR, 'regions.json'), 'utf8'));
}

export function sha256(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex');
}

// Deterministic 32-bit integer hash of two integers.
export function hash2(a, b, seed = 0) {
  let h = (Math.imul(a | 0, 0x9E3779B1) ^ Math.imul(b | 0, 0x85EBCA6B) ^ (seed | 0)) >>> 0;
  h ^= h >>> 16; h = Math.imul(h, 0x7FEB352D) >>> 0;
  h ^= h >>> 15; h = Math.imul(h, 0x846CA68B) >>> 0;
  h ^= h >>> 16;
  return h >>> 0;
}

export function makeProjector(proj) {
  if (proj.kind !== 'equirect_v1') throw new Error('unknown projection ' + proj.kind);
  const k = proj.radius_m * Math.PI / 180;
  const c = Math.cos(proj.lat0 * Math.PI / 180);
  return {
    x: lon => (lon - proj.lon0) * c * k,
    z: lat => -(lat - proj.lat0) * k,
    lon: x => x / (c * k) + proj.lon0,
    lat: z => proj.lat0 - z / k,
  };
}

export function validateRegions(cfg) {
  const ids = new Set();
  const R = cfg.regions;
  for (const r of R) {
    if (ids.has(r.id)) throw new Error('duplicate region id ' + r.id);
    ids.add(r.id);
    if (!(r.cell_min[0] <= r.cell_max[0] && r.cell_min[1] <= r.cell_max[1])) throw new Error('bad cell range in ' + r.id);
    if (!(Number.isInteger(r.margin_cells) && r.margin_cells >= 0)) throw new Error('bad margin in ' + r.id);
  }
  for (let i = 0; i < R.length; i++) for (let j = i + 1; j < R.length; j++) {
    const a = R[i], b = R[j];
    const ox = a.cell_min[0] <= b.cell_max[0] && b.cell_min[0] <= a.cell_max[0];
    const oz = a.cell_min[1] <= b.cell_max[1] && b.cell_min[1] <= a.cell_max[1];
    if (ox && oz) throw new Error(`walkable cells of regions ${a.id} and ${b.id} overlap`);
  }
}

// JSON with LF and a trailing newline; arrays of numbers stay on one line.
export function stableJson(v, indent = '') {
  if (Array.isArray(v)) {
    if (v.every(e => e === null || typeof e !== 'object')) return JSON.stringify(v);
    if (v.every(e => Array.isArray(e) && e.every(q => typeof q !== 'object'))) return JSON.stringify(v);
    return '[\n' + v.map(e => indent + ' ' + stableJson(e, indent + ' ')).join(',\n') + '\n' + indent + ']';
  }
  if (v && typeof v === 'object') {
    const ks = Object.keys(v);
    if (!ks.length) return '{}';
    return '{\n' + ks.map(k => indent + ' ' + JSON.stringify(k) + ': ' + stableJson(v[k], indent + ' ')).join(',\n') + '\n' + indent + '}';
  }
  return JSON.stringify(v);
}
