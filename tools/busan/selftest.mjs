#!/usr/bin/env node
// Self-test of the Busan map-pack converter.
//  1. builds every region twice into temp folders and requires byte-identical output,
//  2. decodes each pack with lib/decode.mjs (shares no code with the encoder) and checks the format invariants,
//  3. if packs exist in the repo (data/maps/busan), requires them to equal a fresh build,
//  4. checks the Transverse Mercator code of the V-World buildings against a second, independent formula.
// usage: node tools/busan/selftest.mjs [--data=<dir>] [--keep]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { findRepoRoot, loadConfig, parseArgs, resolveDataDir } from './lib/common.mjs';
import { buildAll } from './lib/build.mjs';
import { decodePack, tileGrid } from './lib/decode.mjs';
import { makeTm, parsePrj } from './lib/tm.mjs';
import { kindOfUse, useNumber } from './lib/convert.mjs';

const args = parseArgs(process.argv.slice(2));
const root = findRepoRoot();
const dataDir = resolveDataDir(args);
const cfg = loadConfig();
const failures = [];
let checks = 0;
const ok = (cond, msg) => { checks++; if (!cond) { if (failures.length < 60) console.error('  FAIL: ' + msg); failures.push(msg); } return cond; };
const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const listFiles = d => fs.readdirSync(d, { recursive: true }).map(String).filter(f => fs.statSync(path.join(d, f)).isFile()).map(f => f.replace(/\\/g, '/')).sort();

const HEADER_KEYS = ['map_id', 'region_id', 'content_version', 'projection', 'cell_size_m', 'tile_m', 'cell_min', 'cell_max', 'margin_cells', 'height', 'spawns', 'sources', 'counts'];
const SURF_NAMES = ['ground', 'road_major', 'road_minor', 'alley', 'footpath', 'steps', 'sand', 'paved'];
const KIND_NAMES = ['apartment', 'house', 'villa', 'commercial', 'school', 'church', 'warehouse', 'other'];
const ZONE_NAMES = ['villa', 'detached', 'commercial'];
const STRUCTURE_LIMIT = 4000;

function checkPack(buf, region, expectSea) {
  const id = region.id, T = m => `[${id}] ${m}`;
  ok(buf.toString('latin1', 0, 4) === 'LHMP', T('magic'));
  const p = decodePack(buf);
  const h = p.header;
  ok(p.errors.length === 0, T('decode errors: ' + p.errors.join('; ')));
  ok(p.version === 1 && p.reserved === 0, T('format_version 1 / reserved 0'));
  ok(JSON.stringify(p.sectionOrder) === JSON.stringify(['HGT1', 'CELL', 'TILE', 'BLDG', 'LOTS']), T('section order ' + p.sectionOrder));
  ok(JSON.stringify(Object.keys(h)) === JSON.stringify(HEADER_KEYS), T('header key order'));
  ok(JSON.stringify(h) === p.headerText, T('header JSON is compact and canonical'));
  ok(h.map_id === cfg.map_id && h.region_id === id && h.content_version === region.content_version, T('header ids'));
  ok(JSON.stringify(h.projection) === JSON.stringify({ kind: 'equirect_v1', lat0: 35.12, lon0: 129.105, radius_m: 6378137 }), T('projection'));
  ok(h.cell_size_m === 50 && h.tile_m === 1, T('cell/tile size'));
  ok(JSON.stringify(h.cell_min) === JSON.stringify(region.cell_min) && JSON.stringify(h.cell_max) === JSON.stringify(region.cell_max) && h.margin_cells === region.margin_cells, T('cell range'));
  ok(JSON.stringify(Object.keys(h.height)) === JSON.stringify(['lattice_m', 'unit', 'origin_tile', 'size']) && h.height.lattice_m === 5 && h.height.unit === 'cm', T('height block'));
  ok(Array.isArray(h.sources) && h.sources.length >= 1 && h.sources.every(s => JSON.stringify(Object.keys(s)) === JSON.stringify(['file', 'sha256', 'license']) && /^[0-9a-f]{64}$/.test(s.sha256)), T('sources'));
  // buildings are V-World only: no OSM building file among the sources, and the shapefile is named
  ok(!h.sources.some(s => /building/i.test(s.file) && /ODbL/i.test(s.license)), T('no OSM building source'));
  ok(h.sources.some(s => s.file.endsWith('.shp') && s.license.startsWith('CC BY')) && h.sources.some(s => s.file.endsWith('.dbf') && s.license.startsWith('CC BY')), T('V-World shapefile among the sources'));

  const g = tileGrid(p), m = h.margin_cells;
  const nwx = h.cell_max[0] - h.cell_min[0] + 1, nwz = h.cell_max[1] - h.cell_min[1] + 1;
  ok(h.height.origin_tile[0] === g.ox && h.height.origin_tile[1] === g.oz, T('height origin_tile'));
  const lw = g.W / 5 + 1, lh = g.H / 5 + 1;
  ok(h.height.size[0] === lw && h.height.size[1] === lh, T('height size'));
  ok(p.hgtBytes === lw * lh * 2, T(`HGT1 size ${p.hgtBytes} != ${lw * lh * 2}`));

  // cells
  ok(p.cells.length === g.ncx * g.ncz && p.cellBytes === 4 + p.cells.length * 14, T(`CELL count ${p.cells.length} != ${g.ncx * g.ncz}`));
  let expectOff = 0, allWaterCells = 0;
  const water = [0, 0, 0, 0], surface = new Array(8).fill(0);
  let forest = 0, grass = 0;
  p.cells.forEach((c, i) => {
    const ex = g.cx0 + (i % g.ncx), ez = g.cz0 + Math.floor(i / g.ncx);
    ok(c.cx === ex && c.cz === ez, T(`cell ${i} is (${c.cx},${c.cz}), expected (${ex},${ez}) in (cz,cx) order`));
    ok(c.pad === 0, T(`cell ${i} pad byte`));
    ok(c.offset === expectOff, T(`cell ${i} offset not contiguous`));
    expectOff += c.length;
    ok(c.rleOk, T(`cell (${c.cx},${c.cz}) RLE does not expand to 2500 tiles`));
    const walk = c.cx >= h.cell_min[0] && c.cx <= h.cell_max[0] && c.cz >= h.cell_min[1] && c.cz <= h.cell_max[1];
    let aw = true, badBits = false;
    for (const t of c.tiles) { const w = (t >> 3) & 3; if (w !== 1) aw = false; if ((t & 128) || w === 3) badBits = true; water[w]++; surface[t & 7]++; if (t & 32) forest++; if (t & 64) grass++; }
    ok(!badBits, T(`cell (${c.cx},${c.cz}) uses reserved tile bits`));
    ok(c.flags === ((walk ? 1 : 4) | (aw ? 2 : 0)), T(`cell (${c.cx},${c.cz}) flags ${c.flags}`));
    if (aw) allWaterCells++;
  });
  ok(expectOff === p.tileBytes, T('TILE length equals the sum of cell lengths'));
  for (let i = 0; i < g.W * g.H; i++) {
    const t = g.tiles[i], s = t & 7, w = (t >> 3) & 3;
    if ((t & 96) && ((s >= 1 && s <= 5) || w !== 0)) { ok(false, T('vegetation bit on a road or water tile')); break; }
    if (w === 2 && !(s >= 1 && s <= 5)) { ok(false, T('BRIDGE tile without a road class')); break; }
  }

  const inWalk = (x, z, w, d) => x >= g.wx0 && z >= g.wz0 && x + w <= g.wx1 && z + d <= g.wz1;
  const surfAt = (x, z) => g.at(x, z) & 7, waterAt = (x, z) => (g.at(x, z) >> 3) & 3;

  // buildings
  ok(p.bldgBytes === 4 + p.buildings.length * 16, T('BLDG size'));
  const occ = new Uint8Array(g.W * g.H); // 1 building, 2 building halo
  const kinds = new Array(8).fill(0), levelBands = new Array(7).fill(0);
  p.buildings.forEach((b, i) => {
    const B = `building ${i} (${b.x},${b.z} ${b.w}x${b.d})`;
    if (i) { const a = p.buildings[i - 1]; ok(a.z < b.z || (a.z === b.z && a.x < b.x), T(B + ' not sorted (z,x)')); }
    ok(b.w >= 4 && b.w <= 80 && b.d >= 4 && b.d <= 80, T(B + ' size out of 4..80'));
    ok(b.kind <= 7 && b.levels >= 1 && b.levels <= 60 && b.basement <= 15 && b.use <= 33999, T(B + ' kind/levels/basement/use'));
    levelBands[b.levels >= 20 ? 6 : b.levels >= 10 ? 5 : b.levels >= 5 ? 4 : b.levels - 1]++;
    ok(b.sides >= 1 && b.sides <= 15, T(B + ' sides_mask'));
    if (!ok(inWalk(b.x - 1, b.z - 1, b.w + 2, b.d + 2), T(B + ' not a tile inside the walkable cells'))) return;
    kinds[b.kind]++;
    let bad = '';
    for (let z = b.z; z < b.z + b.d; z++) for (let x = b.x; x < b.x + b.w; x++) {
      const s = surfAt(x, z), w = waterAt(x, z), k = x - g.ox + (z - g.oz) * g.W;
      if (s >= 1 && s <= 5) bad = 'covers a street, alley, footpath or steps tile';
      if (w !== 0) bad = 'covers a water tile';
      if (occ[k]) bad = 'overlaps or touches another building';
    }
    ok(!bad, T(B + ' ' + bad));
    for (let z = b.z - 1; z <= b.z + b.d; z++) for (let x = b.x - 1; x <= b.x + b.w; x++) {
      const lx = x - g.ox, lz = z - g.oz;
      if (lx < 0 || lz < 0 || lx >= g.W || lz >= g.H) continue;
      const inside = x >= b.x && x < b.x + b.w && z >= b.z && z < b.z + b.d;
      if (((g.tiles[lx + lz * g.W] >> 3) & 3) !== 0) ok(false, T(B + ' has water within one tile'));
      if (inside) occ[lx + lz * g.W] = 1; else if (!occ[lx + lz * g.W]) occ[lx + lz * g.W] = 2;
    }
  });
  // a second pass for the gap: no footprint tile may sit in another building's halo
  p.buildings.forEach((b, i) => {
    for (let j = i + 1; j < p.buildings.length; j++) {
      const a = p.buildings[j];
      if (a.z > b.z + b.d) break;
      if (a.x < b.x + b.w + 1 && b.x < a.x + a.w + 1 && a.z < b.z + b.d + 1 && b.z < a.z + a.d + 1) ok(false, T(`buildings ${i} and ${j} closer than 1 tile`));
    }
  });
  checks++;

  // lots
  ok(p.lotsBytes === 4 + p.lots.length * 12, T('LOTS size'));
  const steep = (x, z) => {
    const i = Math.floor((x - g.ox) / 5), j = Math.floor((z - g.oz) / 5);
    const a = p.heights[i + j * lw], b = p.heights[i + 1 + j * lw], c = p.heights[i + (j + 1) * lw], d = p.heights[i + 1 + (j + 1) * lw];
    const e = Math.max(Math.abs(b - a), Math.abs(d - c), Math.abs(c - a), Math.abs(d - b)) / 500;
    const q = Math.max(Math.abs(d - a), Math.abs(c - b)) / (500 * Math.SQRT2);
    return Math.max(e, q) > 0.35 + 1e-9;
  };
  const lotOcc = new Uint8Array(g.W * g.H);
  const zones = [0, 0, 0], perCell = new Map();
  let prevKey = null;
  p.lots.forEach((l, i) => {
    const Lt = `lot ${i} (${l.x},${l.z} ${l.w}x${l.d})`;
    const cx = Math.floor(l.x / 50), cz = Math.floor(l.z / 50);
    const key = [cz, cx, l.z, l.x];
    if (prevKey) ok(key.findIndex((v, k) => v !== prevKey[k]) >= 0 && key[key.findIndex((v, k) => v !== prevKey[k])] > prevKey[key.findIndex((v, k) => v !== prevKey[k])], T(Lt + ' not sorted (cz,cx,z,x)'));
    prevKey = key;
    ok(l.w >= 8 && l.d >= 8, T(Lt + ' smaller than 8x8'));
    ok(l.zone <= 2, T(Lt + ' zone'));
    ok(l.sides >= 1 && l.sides <= 15, T(Lt + ' sides_mask'));
    const lx = l.x - cx * 50, lz = l.z - cz * 50;
    ok(lx >= 1 && lz >= 1 && lx + l.w <= 49 && lz + l.d <= 49, T(Lt + ' not inside one cell with a 1-tile border'));
    if (!ok(cx >= h.cell_min[0] && cx <= h.cell_max[0] && cz >= h.cell_min[1] && cz <= h.cell_max[1], T(Lt + ' not in a walkable cell'))) return;
    zones[l.zone]++;
    const e = perCell.get(cx + ',' + cz) || { lots: 0, est: 0 };
    e.lots++; e.est += l.w * l.d + 2 * (l.w + l.d); perCell.set(cx + ',' + cz, e);
    let bad = '';
    for (let z = l.z; z < l.z + l.d; z++) for (let x = l.x; x < l.x + l.w; x++) {
      const t = g.at(x, z), k = x - g.ox + (z - g.oz) * g.W;
      if ((t & 7) !== 0) bad = 'on a non-GROUND tile';
      else if (((t >> 3) & 3) !== 0) bad = 'on water';
      else if (t & 32) bad = 'on forest';
      else if (occ[k]) bad = 'within 1 tile of a real building';
      else if (lotOcc[k]) bad = 'overlaps another lot';
      else if (steep(x, z)) bad = 'on a slope over 35%';
      lotOcc[k] = 1;
    }
    for (let z = l.z - 1; z <= l.z + l.d && !bad; z++) for (let x = l.x - 1; x <= l.x + l.w; x++) { const s = surfAt(x, z); if (s >= 1 && s <= 3) { bad = 'within 1 tile of a road (class 1-3)'; break; } }
    ok(!bad, T(Lt + ' ' + bad));
  });
  let maxLots = 0, maxEst = 0, maxCell = '';
  for (let cz = h.cell_min[1]; cz <= h.cell_max[1]; cz++) for (let cx = h.cell_min[0]; cx <= h.cell_max[0]; cx++) {
    const k = cx + ',' + cz, e = perCell.get(k) || { lots: 0, est: 0 };
    if (e.lots > maxLots) maxLots = e.lots;
    // estimated structure pieces of the cell: lot floors + lot walls + real-building floors and outer edges inside the cell
    let bt = 0;
    for (let z = cz * 50; z < cz * 50 + 50; z++) for (let x = cx * 50; x < cx * 50 + 50; x++) {
      const i = x - g.ox + (z - g.oz) * g.W;
      if (occ[i] !== 1) continue;
      bt++;
      if (occ[i - 1] !== 1) bt++; if (occ[i + 1] !== 1) bt++; if (occ[i - g.W] !== 1) bt++; if (occ[i + g.W] !== 1) bt++;
    }
    if (e.est + bt > maxEst) { maxEst = e.est + bt; maxCell = k; }
  }
  ok(maxEst < STRUCTURE_LIMIT, T(`densest cell ${maxCell} estimates ${maxEst} structure pieces (limit ${STRUCTURE_LIMIT})`));

  // spawns, counts
  ok(Array.isArray(h.spawns) && h.spawns.length >= 1 && h.spawns.length <= 8, T('spawn count ' + h.spawns.length));
  for (const [x, z] of h.spawns) {
    const s = surfAt(x, z);
    ok(Number.isInteger(x) && Number.isInteger(z) && (s === 2 || s === 3) && waterAt(x, z) === 0, T(`spawn (${x},${z}) is not a ROAD_MINOR/ALLEY land tile`));
    ok(x >= g.wx0 + 12 && z >= g.wz0 + 12 && x < g.wx1 - 12 && z < g.wz1 - 12, T(`spawn (${x},${z}) closer than 12 tiles to the region edge`));
  }
  ok(h.counts.cells === nwx * nwz && h.counts.buildings === p.buildings.length && h.counts.lots === p.lots.length, T('header counts'));
  if (expectSea) ok(water[1] > 0, T('expected sea tiles, found none'));

  let hmin = 65535, hmax = 0;
  for (const v of p.heights) { if (v < hmin) hmin = v; if (v > hmax) hmax = v; }
  return {
    cells: `${nwx * nwz} walkable + ${p.cells.length - nwx * nwz} margin (${allWaterCells} all-water)`,
    tiles_by_surface: Object.fromEntries(SURF_NAMES.map((n, i) => [n, surface[i]])),
    water_tiles: water[1], bridge_tiles: water[2], forest_tiles: forest, grass_tiles: grass,
    buildings: p.buildings.length, buildings_by_kind: Object.fromEntries(KIND_NAMES.map((n, i) => [n, kinds[i]]).filter(e => e[1])),
    buildings_by_storeys: Object.fromEntries(['1', '2', '3', '4', '5-9', '10-19', '20+'].map((n, i) => [n, levelBands[i]])),
    buildings_with_basement: p.buildings.filter(b => b.basement > 0).length, buildings_with_use_code: p.buildings.filter(b => b.use > 0).length,
    lots: p.lots.length, lots_by_zone: Object.fromEntries(ZONE_NAMES.map((n, i) => [n, zones[i]])),
    max_lots_per_cell: maxLots, densest_cell: `${maxCell} ~${maxEst} structure pieces (limit ${STRUCTURE_LIMIT})`,
    height_cm: `${hmin}..${hmax}`, steps_tiles: surface[5], spawns: h.spawns.length, first_spawn: JSON.stringify(h.spawns[0]),
  };
}

// ---- Transverse Mercator (lib/tm.mjs) against Snyder's series, written out separately here ----
{
  const prj = 'PROJCS["Korea_2000_Korea_Central_Belt_2010", GEOGCS["GCS_Korea_2000", DATUM["D_Korea_2000", SPHEROID["GRS_1980", 6378137.0, 298.257222101]], PRIMEM["Greenwich", 0.0], UNIT["degree", 0.017453292519943295]], PROJECTION["Transverse_Mercator"], PARAMETER["central_meridian", 127.0], PARAMETER["latitude_of_origin", 38.0], PARAMETER["scale_factor", 1.0], PARAMETER["false_easting", 200000.0], PARAMETER["false_northing", 600000.0], UNIT["m", 1.0], AUTHORITY["EPSG","5186"]]';
  const c = parsePrj(prj), tm = makeTm(c);
  ok(c.epsg === 5186 && c.lon0 === 127 && c.lat0 === 38 && c.k0 === 1 && c.fe === 200000 && c.fn === 600000 && c.a === 6378137 && c.invf === 298.257222101, 'parsePrj reads EPSG:5186');
  let threw = false;
  try { parsePrj(prj.replace('Transverse_Mercator', 'Lambert_Conformal_Conic')); } catch { threw = true; }
  ok(threw, 'parsePrj refuses another projection');
  const o = tm.forward(127, 38);
  ok(Math.abs(o[0] - 200000) < 1e-6 && Math.abs(o[1] - 600000) < 1e-6, 'TM: the origin maps to the false easting/northing');
  const snyder = (lon, lat) => {
    const f = 1 / c.invf, e2 = f * (2 - f), ep2 = e2 / (1 - e2), rad = Math.PI / 180;
    const M = p => c.a * ((1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 ** 3 / 256) * p - (3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * e2 ** 3 / 1024) * Math.sin(2 * p) + (15 * e2 * e2 / 256 + 45 * e2 ** 3 / 1024) * Math.sin(4 * p) - 35 * e2 ** 3 / 3072 * Math.sin(6 * p));
    const p = lat * rad, N = c.a / Math.sqrt(1 - e2 * Math.sin(p) ** 2), T = Math.tan(p) ** 2, C = ep2 * Math.cos(p) ** 2, A = (lon - c.lon0) * rad * Math.cos(p);
    return [c.fe + c.k0 * N * (A + (1 - T + C) * A ** 3 / 6 + (5 - 18 * T + T * T + 72 * C - 58 * ep2) * A ** 5 / 120),
      c.fn + c.k0 * (M(p) - M(c.lat0 * rad) + N * Math.tan(p) * (A * A / 2 + (5 - T + 9 * C + 4 * C * C) * A ** 4 / 24 + (61 - 58 * T + T * T + 600 * C - 330 * ep2) * A ** 6 / 720))];
  };
  for (const [lon, lat] of [[129.1105, 35.1135], [129.105, 35.12], [129.0, 35.0], [129.3, 35.3], [128.8, 35.05]]) {
    const a = tm.forward(lon, lat), b = snyder(lon, lat), back = tm.inverse(a[0], a[1]);
    ok(Math.hypot(a[0] - b[0], a[1] - b[1]) < 0.01, `TM forward agrees with Snyder's series within 1 cm at (${lon}, ${lat}): ${Math.hypot(a[0] - b[0], a[1] - b[1]).toExponential(2)} m`);
    ok(Math.abs(back[0] - lon) < 1e-9 && Math.abs(back[1] - lat) < 1e-9, `TM inverse(forward) returns (${lon}, ${lat})`);
  }
  ok(kindOfUse('02000', 15, 900) === 0 && kindOfUse('02000', 4, 200) === 2 && kindOfUse('01000', 2, 80) === 1 && kindOfUse('01000', 3, 80) === 2 && kindOfUse('04000', 3, 80) === 3 && kindOfUse('06000', 1, 80) === 5
    && kindOfUse('10000', 4, 80) === 4 && kindOfUse('18000', 1, 80) === 6 && kindOfUse('', 0, 60) === 1 && kindOfUse('', 0, 400) === 7 && kindOfUse('Z3401', 1, 80) === 5 && kindOfUse('Z0000', 1, 80) === 7 && kindOfUse('04201', 1, 80) === 5, 'kindOfUse');
  ok(useNumber('02000') === 2000 && useNumber('') === 0 && useNumber('Z3001') === 0, 'useNumber');
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lhmp-selftest-'));
try {
  const dirs = ['a', 'b'].map(n => ({ out: path.join(tmp, n, 'out'), inter: path.join(tmp, n, 'inter') }));
  for (const d of dirs) buildAll({ cfg, dataDir, outDir: d.out, interDir: d.inter });

  // determinism: packs, index and intermediate data
  for (const k of ['out', 'inter']) {
    const fa = listFiles(dirs[0][k]), fb = listFiles(dirs[1][k]);
    ok(JSON.stringify(fa) === JSON.stringify(fb), `two builds produce the same file list (${k})`);
    for (const f of fa) ok(fs.readFileSync(path.join(dirs[0][k], f)).equals(fs.readFileSync(path.join(dirs[1][k], f))), `two builds are byte-identical: ${k}/${f}`);
  }

  const idxText = fs.readFileSync(path.join(dirs[0].out, 'index.json'), 'utf8');
  const index = JSON.parse(idxText);
  ok(!idxText.includes('\r') && idxText.endsWith('\n'), 'index.json uses LF');
  ok(JSON.stringify(Object.keys(index)) === JSON.stringify(['map_id', 'format_version', 'projection', 'attribution', 'regions']), 'index.json key order');
  ok(index.map_id === cfg.map_id && index.format_version === 1 && index.attribution.includes('OpenStreetMap') && index.attribution.includes('국토교통부 GIS건물통합정보(브이월드), CC BY'), 'index.json head (both attributions)');
  ok(JSON.stringify(index.regions.map(r => r.id)) === JSON.stringify(cfg.regions.map(r => r.id)), 'index.json regions follow regions.json order');
  ok(index.regions.filter(r => r.default).length >= 1 && index.regions[0].default === true, 'first region is a default region');
  for (let i = 0; i < index.regions.length; i++) for (let j = i + 1; j < index.regions.length; j++) {
    const a = index.regions[i], b = index.regions[j];
    ok(!(a.cell_min[0] <= b.cell_max[0] && b.cell_min[0] <= a.cell_max[0] && a.cell_min[1] <= b.cell_max[1] && b.cell_min[1] <= a.cell_max[1]), `walkable cells of ${a.id} and ${b.id} do not overlap`);
  }

  const repoDir = path.join(root, 'data', 'maps', 'busan');
  index.regions.forEach((r, i) => {
    const region = cfg.regions[i];
    ok(JSON.stringify(Object.keys(r)) === JSON.stringify(['id', 'file', 'content_version', 'sha256', 'cell_min', 'cell_max', 'margin_cells', 'default']), `[${r.id}] index entry key order`);
    ok(r.file === r.id + '.lhmap', `[${r.id}] index file name`);
    const buf = fs.readFileSync(path.join(dirs[0].out, r.file));
    ok(sha(buf) === r.sha256, `[${r.id}] index.json sha256 equals the file's`);
    const s = checkPack(buf, region, r.id === 'namgu_yongho_south');
    console.log(`== ${r.id}: ${buf.length} bytes, sha256 ${r.sha256}`);
    for (const [k, v] of Object.entries(s)) console.log(`   ${k}: ${typeof v === 'object' ? JSON.stringify(v) : v}`);
    const rp = path.join(repoDir, r.file);
    if (fs.existsSync(rp)) ok(fs.readFileSync(rp).equals(buf), `[${r.id}] pack in the repo (${path.relative(root, rp)}) equals a fresh build - run build_pack.mjs`);
    else console.log(`   (no pack in the repo yet: ${path.relative(root, rp)})`);
  });
  const ri = path.join(repoDir, 'index.json');
  if (fs.existsSync(ri)) ok(fs.readFileSync(ri, 'utf8') === idxText, 'index.json in the repo equals a fresh build - run build_pack.mjs');
} catch (e) {
  ok(false, 'exception: ' + (e.stack || e.message));
} finally {
  if (!args.keep) fs.rmSync(tmp, { recursive: true, force: true }); else console.log('kept ' + tmp);
}
console.log(failures.length ? `SELFTEST FAILED: ${failures.length} failure(s) in ${checks} checks` : `SELFTEST OK: ${checks} checks`);
process.exit(failures.length ? 1 : 0);
