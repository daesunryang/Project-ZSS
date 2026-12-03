// Builds every region of regions.json into <outDir>/<id>.lhmap + index.json (+ intermediate JSON).
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { makeProjector, sha256, stableJson, validateRegions } from './common.mjs';
import { loadVworld, vworldOutlines } from './vworld.mjs';
import { convertRegion, KIND_NAMES, ZONE_NAMES, CELL } from './convert.mjs';
import { encodePack } from './pack.mjs';

const INPUTS = [
  { key: 'roads', file: 'A_roads_etc.json', rel: 'osm_overpass/A_roads_etc.json', license: 'ODbL 1.0' },
  { key: 'dem', file: 'N35E129.hgt.gz', rel: 'dem_srtm_skadi/N35E129.hgt.gz', license: 'Public Domain (NASA SRTM)' },
];

// Buildings are V-World only (CC BY). OSM building outlines are not read, so the ODbL share-alike terms
// never reach the buildings of a pack.
export function loadInputs(dataDir, cfg, interDir, log = () => {}) {
  const inputs = {}, sources = [];
  for (const s of INPUTS) {
    const p = path.join(dataDir, s.rel);
    if (!fs.existsSync(p)) throw new Error(`input not found: ${p} (set --data=<dir> or BUSAN_DATA_DIR)`);
    const raw = fs.readFileSync(p);
    sources.push({ file: s.file, sha256: sha256(raw), license: s.license });
    if (s.key === 'dem') {
      inputs.dem = zlib.gunzipSync(raw);
      if (inputs.dem.length !== 3601 * 3601 * 2) throw new Error('unexpected SRTM size ' + inputs.dem.length);
    } else inputs[s.key] = JSON.parse(raw.toString('utf8')).elements;
  }
  const extract = loadVworld({ cfg, proj: makeProjector(cfg.projection), dataDir, interDir, log });
  inputs.vworld = vworldOutlines(extract);
  for (const s of extract.sources) sources.push({ file: s.file, sha256: s.sha256, license: s.license });
  return { inputs, sources };
}

const LEVEL_BANDS = [['1', 1, 1], ['2', 2, 2], ['3', 3, 3], ['4', 4, 4], ['5-9', 5, 9], ['10-19', 10, 19], ['20+', 20, Infinity]];

export function summarize(model) {
  const [W, H] = model.size, m = model.region.margin_cells, [ncx, ncz] = model.cellCount;
  const surface = new Array(8).fill(0), water = [0, 0, 0, 0];
  let forest = 0, grass = 0;
  for (let i = 0; i < W * H; i++) { const t = model.tiles[i]; surface[t & 7]++; water[(t >> 3) & 3]++; if (t & 32) forest++; if (t & 64) grass++; }
  const kinds = Object.fromEntries(KIND_NAMES.map(k => [k, 0])), zones = Object.fromEntries(ZONE_NAMES.map(k => [k, 0]));
  const levels = Object.fromEntries(LEVEL_BANDS.map(b => [b[0], 0]));
  for (const b of model.buildings) { kinds[KIND_NAMES[b.kind]]++; levels[LEVEL_BANDS.find(q => b.levels >= q[1] && b.levels <= q[2])[0]]++; }
  const perCell = new Map();
  for (const l of model.lots) {
    zones[ZONE_NAMES[l.zone]]++;
    const k = l.cx + ',' + l.cz, e = perCell.get(k) || { lots: 0, est: 0 };
    e.lots++; e.est += l.w * l.d + 2 * (l.w + l.d); perCell.set(k, e);
  }
  let maxLots = 0, maxEst = 0, maxEstCell = '';
  for (const [k, e] of perCell) { if (e.lots > maxLots) maxLots = e.lots; if (e.est > maxEst) { maxEst = e.est; maxEstCell = k; } }
  let hmin = 65535, hmax = 0;
  for (const v of model.lattice.data) { if (v < hmin) hmin = v; if (v > hmax) hmax = v; }
  return {
    cells_walkable: (ncx - 2 * m) * (ncz - 2 * m), cells_total: ncx * ncz, tiles: W * H,
    surface: { ground: surface[0], road_major: surface[1], road_minor: surface[2], alley: surface[3], footpath: surface[4], steps: surface[5], sand: surface[6], paved: surface[7] },
    water: { land: water[0], water: water[1], bridge: water[2] }, forest_tiles: forest, grass_tiles: grass,
    buildings: model.buildings.length, buildings_by_kind: kinds, buildings_by_levels: levels, building_stats: model.intermediate.building_stats, lots: model.lots.length, lots_by_zone: zones,
    max_lots_per_cell: maxLots, densest_cell_lot_pieces: maxEst, densest_cell: maxEstCell,
    height_cm: [hmin, hmax], spawns: model.spawns.length,
  };
}

function writeText(p, s) { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, s.replace(/\r\n/g, '\n')); }

export function buildAll({ cfg, dataDir, outDir, interDir, only, log = () => {} }) {
  validateRegions(cfg);
  if (CELL !== cfg.cell_size_m || cfg.tile_m !== 1) throw new Error('cell_size_m must be 50 and tile_m 1');
  const { inputs, sources } = loadInputs(dataDir, cfg, interDir, log);
  const results = [];
  fs.mkdirSync(outDir, { recursive: true });
  for (const region of cfg.regions) {
    if (only && only !== region.id) continue;
    const model = convertRegion(cfg, region, inputs);
    if (model.spawns.length < 1) throw new Error(`region ${region.id}: no spawn tile found (needs a ROAD_MINOR/ALLEY tile >= 12 tiles inside)`);
    const pack = encodePack(cfg, model, sources);
    const file = region.id + '.lhmap';
    fs.writeFileSync(path.join(outDir, file), pack);
    const summary = summarize(model);
    const digest = sha256(pack);
    if (interDir) {
      const d = path.join(interDir, region.id);
      writeText(path.join(d, 'roads.json'), stableJson(model.intermediate.roads) + '\n');
      writeText(path.join(d, 'buildings.json'), stableJson(model.intermediate.buildings) + '\n');
      writeText(path.join(d, 'lots.json'), stableJson(model.lots.map(l => ({ cell: [l.cx, l.cz], rect: [l.x, l.z, l.w, l.d], zone: ZONE_NAMES[l.zone], sides_mask: l.sides }))) + '\n');
      writeText(path.join(d, 'mask_summary.json'), stableJson({ region: region.id, pack_sha256: digest, pack_bytes: pack.length, summary, water: model.intermediate.water, warnings: model.warnings, sources }) + '\n');
    }
    for (const w of model.warnings) log(`  warning [${region.id}]: ${w}`);
    results.push({ region, file, bytes: pack.length, sha256: digest, summary, warnings: model.warnings });
  }
  if (!only) {
    const index = {
      map_id: cfg.map_id, format_version: cfg.format_version, projection: cfg.projection, attribution: cfg.attribution,
      regions: results.map(r => ({ id: r.region.id, file: r.file, content_version: r.region.content_version, sha256: r.sha256, cell_min: r.region.cell_min, cell_max: r.region.cell_max, margin_cells: r.region.margin_cells, default: r.region.default === true })),
    };
    writeText(path.join(outDir, 'index.json'), stableJson(index) + '\n');
  }
  return results;
}
