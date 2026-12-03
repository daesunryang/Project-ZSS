#!/usr/bin/env node
// Measures how well the V-World building outlines (EPSG:5186 -> lon/lat -> equirect_v1) sit on the OSM map.
// Nothing is written and nothing here goes into a pack: OSM building outlines are read ONLY to measure the
// offset between the two data sets.
//  1. share of V-World building area that lies on OSM carriageways, for the outlines as converted and for
//     the same outlines moved by a few metres: a correct conversion has its minimum at (0, 0);
//  2. V-World outlines paired with OSM outlines of nearly the same area: median centroid offset.
// usage: node tools/busan/check_vworld_alignment.mjs [--data=<dir>] [--intermediate=<dir>]
import fs from 'node:fs';
import path from 'node:path';
import { loadConfig, makeProjector, parseArgs, resolveDataDir } from './lib/common.mjs';
import { roadSpec } from './lib/convert.mjs';
import { loadVworld, vworldOutlines } from './lib/vworld.mjs';

const args = parseArgs(process.argv.slice(2));
const dataDir = resolveDataDir(args);
const interDir = path.resolve(typeof args.intermediate === 'string' ? args.intermediate : path.join(dataDir, 'intermediate'));
const cfg = loadConfig(), proj = makeProjector(cfg.projection);
const outlines = vworldOutlines(loadVworld({ cfg, proj, dataDir, interDir, log: console.log }));
const osm = f => JSON.parse(fs.readFileSync(path.join(dataDir, 'osm_overpass', f), 'utf8')).elements;

// the walkable cells of every region, as one tile window
let X0 = Infinity, X1 = -Infinity, Z0 = Infinity, Z1 = -Infinity;
for (const r of cfg.regions) { X0 = Math.min(X0, r.cell_min[0] * 50); X1 = Math.max(X1, (r.cell_max[0] + 1) * 50); Z0 = Math.min(Z0, r.cell_min[1] * 50); Z1 = Math.max(Z1, (r.cell_max[1] + 1) * 50); }
const W = X1 - X0, H = Z1 - Z0;
const road = new Uint8Array(W * H);
for (const e of osm('A_roads_etc.json')) {
  if (e.type !== 'way' || !e.geometry || !e.tags || e.tags.highway === undefined) continue;
  const spec = roadSpec(e.tags);
  if (!spec || spec.cls > 2) continue;
  const pts = e.geometry.map(p => [proj.x(p.lon) - X0, proj.z(p.lat) - Z0]), r = spec.width / 2;
  for (let i = 0; i < pts.length - 1; i++) {
    const [ax, az] = pts[i], [bx, bz] = pts[i + 1], dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz;
    for (let tz = Math.max(0, Math.floor(Math.min(az, bz) - r)); tz <= Math.min(H - 1, Math.floor(Math.max(az, bz) + r)); tz++)
      for (let tx = Math.max(0, Math.floor(Math.min(ax, bx) - r)); tx <= Math.min(W - 1, Math.floor(Math.max(ax, bx) + r)); tx++) {
        const px = tx + 0.5 - ax, pz = tz + 0.5 - az;
        const t = l2 > 0 ? Math.min(1, Math.max(0, (px * dx + pz * dz) / l2)) : 0;
        if ((px - t * dx) ** 2 + (pz - t * dz) ** 2 <= r * r) road[tx + tz * W] = 1;
      }
  }
}
const polys = outlines.map(o => o.geometry.map(p => [proj.x(p.lon) - X0, proj.z(p.lat) - Z0]));
function overlap(sx, sz) {
  let on = 0, all = 0;
  for (const pts of polys) {
    let z0 = Infinity, z1 = -Infinity;
    for (const p of pts) { z0 = Math.min(z0, p[1] + sz); z1 = Math.max(z1, p[1] + sz); }
    for (let tz = Math.max(0, Math.floor(z0)); tz <= Math.min(H - 1, Math.floor(z1)); tz++) {
      const zc = tz + 0.5, xs = [];
      for (let i = 0; i < pts.length - 1; i++) {
        const xa = pts[i][0] + sx, za = pts[i][1] + sz, xb = pts[i + 1][0] + sx, zb = pts[i + 1][1] + sz;
        if ((za <= zc && zb > zc) || (zb <= zc && za > zc)) xs.push(xa + (zc - za) / (zb - za) * (xb - xa));
      }
      xs.sort((a, b) => a - b);
      for (let k = 0; k + 1 < xs.length; k += 2)
        for (let tx = Math.max(0, Math.ceil(xs[k] - 0.5)); tx <= Math.min(W - 1, Math.ceil(xs[k + 1] - 0.5) - 1); tx++) { all++; if (road[tx + tz * W]) on++; }
    }
  }
  return [on, all];
}
console.log(`window ${W}x${H} tiles, V-World outlines ${polys.length}`);
console.log('share of building area on OSM carriageways (class 1-2), by shift in metres (x east, z south):');
const rows = [];
for (const sz of [-12, -8, -4, -2, 0, 2, 4, 8, 12]) for (const sx of [-12, -8, -4, -2, 0, 2, 4, 8, 12]) { const [on, all] = overlap(sx, sz); rows.push({ sx, sz, share: on / all }); }
for (const sz of [-12, -8, -4, -2, 0, 2, 4, 8, 12]) console.log(`  z ${String(sz).padStart(3)}: ` + rows.filter(r => r.sz === sz).map(r => (r.share * 100).toFixed(2).padStart(6)).join(' '));
const best = rows.slice().sort((a, b) => a.share - b.share)[0], zero = rows.find(r => r.sx === 0 && r.sz === 0);
console.log(`  as converted: ${(zero.share * 100).toFixed(2)}%; smallest: ${(best.share * 100).toFixed(2)}% at shift (${best.sx}, ${best.sz})`);

const shape = pts => {
  let a2 = 0, sx = 0, sz = 0;
  for (let i = 0; i < pts.length - 1; i++) { const c = pts[i][0] * pts[i + 1][1] - pts[i + 1][0] * pts[i][1]; a2 += c; sx += (pts[i][0] + pts[i + 1][0]) * c; sz += (pts[i][1] + pts[i + 1][1]) * c; }
  return { area: Math.abs(a2) / 2, cx: sx / (3 * a2), cz: sz / (3 * a2) };
};
const inWin = s => s.cx >= 0 && s.cz >= 0 && s.cx < W && s.cz < H;
const vs = polys.map(shape).filter(s => s.area >= 150 && inWin(s));
const os = osm('A_buildings.json').filter(e => e.type === 'way' && e.geometry && e.tags && e.tags.building !== undefined && e.geometry.length >= 4)
  .map(e => shape(e.geometry.map(p => [proj.x(p.lon) - X0, proj.z(p.lat) - Z0]))).filter(s => s.area >= 150 && inWin(s));
const dxs = [], dzs = [];
for (const o of os) {
  let best = null;
  for (const v of vs) {
    const d = Math.hypot(v.cx - o.cx, v.cz - o.cz);
    if (d < 15 && Math.abs(v.area - o.area) / o.area < 0.15 && (!best || d < best.d)) best = { d, dx: v.cx - o.cx, dz: v.cz - o.cz };
  }
  if (best) { dxs.push(best.dx); dzs.push(best.dz); }
}
const med = a => { const s = a.slice().sort((x, y) => x - y); return s.length ? s[Math.floor(s.length / 2)] : NaN; };
console.log(`outlines of >= 150 m2: V-World ${vs.length}, OSM ${os.length}, paired (centroid < 15 m, area within 15%) ${dxs.length}`);
console.log(`  median centroid offset V-World minus OSM: x ${med(dxs).toFixed(2)} m, z ${med(dzs).toFixed(2)} m; median distance ${med(dxs.map((d, i) => Math.hypot(d, dzs[i]))).toFixed(2)} m`);
