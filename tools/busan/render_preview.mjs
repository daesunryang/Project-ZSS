#!/usr/bin/env node
// Top-down preview of a region pack, 1 px per tile (BMP + PNG), written OUTSIDE the repo.
// usage: node tools/busan/render_preview.mjs [--region=<id>] [--packs=<dir>] [--data=<dir>] [--out=<file.bmp>] [--scale=N]
// Without --region every region of index.json is rendered to <data>/intermediate/<id>/preview.bmp (+ .png).
import fs from 'node:fs';
import path from 'node:path';
import { findRepoRoot, parseArgs, resolveDataDir } from './lib/common.mjs';
import { decodePack, tileGrid } from './lib/decode.mjs';
import { encodeBmp, encodePng } from './lib/image.mjs';

const SURF_RGB = [[196, 184, 150], [70, 70, 78], [120, 120, 128], [165, 165, 170], [214, 170, 110], [230, 60, 60], [240, 224, 150], [200, 200, 205]];
const KIND_RGB = [[150, 60, 50], [190, 110, 60], [200, 130, 90], [70, 90, 190], [220, 180, 40], [150, 70, 170], [90, 90, 90], [120, 80, 70]];
const ZONE_RGB = [[245, 225, 190], [250, 240, 160], [190, 210, 250]];

export function renderPack(pack, scale = 1) {
  const g = tileGrid(pack), { W, H } = g;
  const rgb = new Uint8Array(W * H * 3);
  const [lw] = pack.header.height.size, L = pack.header.height.lattice_m;
  const set = (x, z, c) => { if (x < 0 || z < 0 || x >= W || z >= H) return; const i = (x + z * W) * 3; rgb[i] = c[0]; rgb[i + 1] = c[1]; rgb[i + 2] = c[2]; };
  for (let z = 0; z < H; z++) for (let x = 0; x < W; x++) {
    const t = g.tiles[x + z * W], s = t & 7, w = (t >> 3) & 3;
    let c = SURF_RGB[s];
    if (s === 0 || s >= 6) { if (t & 32) c = [70, 130, 70]; else if (t & 64) c = [150, 200, 120]; }
    if (w === 1) c = [60, 110, 190]; else if (w === 2) c = [40, 40, 110];
    // hillshade from the height lattice (light from the north-west)
    const i = Math.min(lw - 2, Math.floor(x / L)), j = Math.floor(z / L);
    const h00 = pack.heights[i + j * lw], h10 = pack.heights[i + 1 + j * lw], h01 = pack.heights[i + (j + 1) * lw] ?? h00;
    let sh = 1 + ((h10 - h00) + (h01 - h00)) / 100 / L * 0.9;
    sh = Math.min(1.25, Math.max(0.7, sh));
    if (w === 1) sh = 1;
    const walk = x + g.ox >= g.wx0 && x + g.ox < g.wx1 && z + g.oz >= g.wz0 && z + g.oz < g.wz1;
    if (!walk) sh *= 0.72;
    set(x, z, [Math.min(255, c[0] * sh), Math.min(255, c[1] * sh), Math.min(255, c[2] * sh)]);
  }
  for (const l of pack.lots) {
    const x0 = l.x - g.ox, z0 = l.z - g.oz, c = ZONE_RGB[l.zone] ?? [255, 0, 255], e = [c[0] * 0.6, c[1] * 0.6, c[2] * 0.6];
    for (let z = 0; z < l.d; z++) for (let x = 0; x < l.w; x++) set(x0 + x, z0 + z, x === 0 || z === 0 || x === l.w - 1 || z === l.d - 1 ? e : c);
    const side = [80, 40, 0];
    if (l.sides & 1) for (let x = 2; x < l.w - 2; x++) set(x0 + x, z0, side);
    if (l.sides & 2) for (let z = 2; z < l.d - 2; z++) set(x0 + l.w - 1, z0 + z, side);
    if (l.sides & 4) for (let x = 2; x < l.w - 2; x++) set(x0 + x, z0 + l.d - 1, side);
    if (l.sides & 8) for (let z = 2; z < l.d - 2; z++) set(x0, z0 + z, side);
  }
  for (const b of pack.buildings) {
    const x0 = b.x - g.ox, z0 = b.z - g.oz, c = KIND_RGB[b.kind] ?? [255, 0, 255];
    for (let z = 0; z < b.d; z++) for (let x = 0; x < b.w; x++) set(x0 + x, z0 + z, x === 0 || z === 0 || x === b.w - 1 || z === b.d - 1 ? [20, 20, 20] : c);
    const side = [255, 255, 255];
    if (b.sides & 1) for (let x = 1; x < b.w - 1; x++) set(x0 + x, z0, side);
    if (b.sides & 2) for (let z = 1; z < b.d - 1; z++) set(x0 + b.w - 1, z0 + z, side);
    if (b.sides & 4) for (let x = 1; x < b.w - 1; x++) set(x0 + x, z0 + b.d - 1, side);
    if (b.sides & 8) for (let z = 1; z < b.d - 1; z++) set(x0, z0 + z, side);
  }
  pack.header.spawns.forEach((s, n) => {
    const x = s[0] - g.ox, z = s[1] - g.oz, r = n === 0 ? 5 : 3;
    for (let d = -r; d <= r; d++) { set(x + d, z, [255, 0, 255]); set(x, z + d, [255, 0, 255]); }
  });
  // walkable border
  for (let x = g.wx0 - g.ox; x < g.wx1 - g.ox; x++) { set(x, g.wz0 - g.oz - 1, [255, 255, 0]); set(x, g.wz1 - g.oz, [255, 255, 0]); }
  for (let z = g.wz0 - g.oz; z < g.wz1 - g.oz; z++) { set(g.wx0 - g.ox - 1, z, [255, 255, 0]); set(g.wx1 - g.ox, z, [255, 255, 0]); }
  if (scale === 1) return { rgb, w: W, h: H };
  const out = new Uint8Array(W * scale * H * scale * 3);
  for (let y = 0; y < H * scale; y++) for (let x = 0; x < W * scale; x++) {
    const s = (Math.floor(x / scale) + Math.floor(y / scale) * W) * 3, d = (x + y * W * scale) * 3;
    out[d] = rgb[s]; out[d + 1] = rgb[s + 1]; out[d + 2] = rgb[s + 2];
  }
  return { rgb: out, w: W * scale, h: H * scale };
}

const args = parseArgs(process.argv.slice(2));
const root = findRepoRoot();
const packDir = path.resolve(typeof args.packs === 'string' ? args.packs : path.join(root, 'data', 'maps', 'busan'));
const dataDir = resolveDataDir(args);
const index = JSON.parse(fs.readFileSync(path.join(packDir, 'index.json'), 'utf8'));
const scale = Math.max(1, parseInt(args.scale, 10) || 1);
for (const r of index.regions) {
  if (typeof args.region === 'string' && args.region !== r.id) continue;
  const pack = decodePack(fs.readFileSync(path.join(packDir, r.file)));
  const img = renderPack(pack, scale);
  const out = path.resolve(typeof args.out === 'string' && typeof args.region === 'string' ? args.out : path.join(dataDir, 'intermediate', r.id, 'preview.bmp'));
  if (!path.relative(root, out).startsWith('..') && !path.isAbsolute(path.relative(root, out))) {
    console.error('refusing to write a preview inside the repo: ' + out); process.exit(1);
  }
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, encodeBmp(img.rgb, img.w, img.h));
  const png = out.replace(/\.bmp$/i, '') + '.png';
  fs.writeFileSync(png, encodePng(img.rgb, img.w, img.h));
  console.log(`${r.id}: ${img.w}x${img.h} -> ${out} , ${png}`);
}
