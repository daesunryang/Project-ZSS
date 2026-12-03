// V-World "GIS building integrated information" (AL_D010, MOLIT, CC BY) -> the building outlines of our
// map window. The raw shapefile (~0.9 GB with its .dbf) is read once into a small extract that is kept
// outside the repository (<data>/intermediate/vworld_buildings_extract.json); packs are built from the
// extract. The extract names the raw files and their sha256, so a pack still says what it was made from.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { stableJson } from './common.mjs';
import { makeTm, parsePrj } from './tm.mjs';
import { openDbf, scanPolygons } from './shapefile.mjs';

export const VWORLD_REL_DIR = 'vworld_buildings/extracted';
export const EXTRACT_NAME = 'vworld_buildings_extract.json';
export const EXTRACT_VERSION = 1;
export const VWORLD_LICENSE = 'CC BY (MOLIT GIS building integrated information, V-World)';
// Metres kept around the window, so a building that only reaches into it is still read.
export const WINDOW_PAD_M = 100;
// Column names of AL_D010 (column_definitions.xlsx, sheet 1, rows 788-816).
const COL = { id: 'A1', use_code: 'A8', height_m: 'A16', levels: 'A26', basement: 'A27' };

function sha256File(p) {
  const h = crypto.createHash('sha256'), fd = fs.openSync(p, 'r'), b = Buffer.alloc(1 << 22);
  for (;;) { const n = fs.readSync(fd, b, 0, b.length, null); if (!n) break; h.update(n === b.length ? b : b.subarray(0, n)); }
  fs.closeSync(fd);
  return h.digest('hex');
}

// The one .shp of a folder and the files beside it.
export function findShapefile(dir) {
  if (!fs.existsSync(dir)) return null;
  const shp = fs.readdirSync(dir).filter(f => f.toLowerCase().endsWith('.shp')).sort();
  if (shp.length !== 1) throw new Error(`expected exactly one .shp in ${dir}, found ${shp.length}`);
  const stem = shp[0].slice(0, -4), at = ext => path.join(dir, stem + ext);
  for (const ext of ['.dbf', '.prj', '.cpg']) if (!fs.existsSync(at(ext))) throw new Error(`missing ${stem + ext} in ${dir}`);
  return { stem, shp: at('.shp'), dbf: at('.dbf'), prj: at('.prj'), cpg: at('.cpg') };
}

// The lon/lat window that holds every region with its margin: [lonMin, latMin, lonMax, latMax].
export function windowOfRegions(cfg, proj) {
  let x0 = Infinity, x1 = -Infinity, z0 = Infinity, z1 = -Infinity;
  for (const r of cfg.regions) {
    const m = r.margin_cells, c = cfg.cell_size_m;
    x0 = Math.min(x0, (r.cell_min[0] - m) * c); x1 = Math.max(x1, (r.cell_max[0] + 1 + m) * c);
    z0 = Math.min(z0, (r.cell_min[1] - m) * c); z1 = Math.max(z1, (r.cell_max[1] + 1 + m) * c);
  }
  const P = WINDOW_PAD_M, r6 = v => Math.round(v * 1e6) / 1e6;
  return [r6(proj.lon(x0 - P)), r6(proj.lat(z1 + P)), r6(proj.lon(x1 + P)), r6(proj.lat(z0 - P))];
}

// Reads the raw shapefile and returns the extract object (not written).
export function extractVworld(files, window) {
  const prjText = fs.readFileSync(files.prj, 'utf8');
  const crs = parsePrj(prjText);
  const tm = makeTm(crs);
  const encoding = fs.readFileSync(files.cpg, 'latin1').trim();
  new TextDecoder(encoding); // throws on an unknown label
  // window in file coordinates: the box of the four corners (a TM grid is slightly rotated)
  const cs = [[window[0], window[1]], [window[2], window[1]], [window[0], window[3]], [window[2], window[3]]].map(c => tm.forward(c[0], c[1]));
  const tw = [Math.min(...cs.map(c => c[0])), Math.min(...cs.map(c => c[1])), Math.max(...cs.map(c => c[0])), Math.max(...cs.map(c => c[1]))];
  const shapes = [];
  const scan = scanPolygons(files.shp, tw, s => shapes.push(s));
  const dbf = openDbf(files.dbf, encoding);
  if (dbf.count !== scan.records) { dbf.close(); throw new Error(`.shp has ${scan.records} records, .dbf ${dbf.count}`); }
  for (const c of Object.values(COL)) if (!dbf.fields.some(f => f.name === c)) { dbf.close(); throw new Error('dbf has no column ' + c); }
  const r3 = v => Math.round(v * 1000) / 1000;
  const buildings = shapes.map(s => {
    const a = dbf.row(s.index);
    const int = v => { const n = Math.round(Number(v)); return Number.isFinite(n) && n > 0 ? n : 0; };
    return {
      rec: s.index, id: a[COL.id], use_code: a[COL.use_code], levels: int(a[COL.levels]), basement: int(a[COL.basement]),
      height_cm: int(Number(a[COL.height_m]) * 100), rings: s.rings.map(r => r.map(p => [r3(p[0]), r3(p[1])])),
    };
  });
  dbf.close();
  return {
    extract_version: EXTRACT_VERSION,
    dataset: 'AL_D010 GIS building integrated information (MOLIT, V-World)', license: VWORLD_LICENSE,
    crs: { epsg: crs.epsg, datum: crs.datum, spheroid: crs.spheroid, a: crs.a, invf: crs.invf, lon0: crs.lon0, lat0: crs.lat0, k0: crs.k0, fe: crs.fe, fn: crs.fn },
    encoding, window, records_in_file: scan.records,
    sources: [files.shp, files.dbf, files.prj].map(p => ({ file: path.basename(p), sha256: sha256File(p), license: VWORLD_LICENSE })),
    buildings,
  };
}

// Returns the extract for `window`: the one in `interDir` when it covers the window, otherwise a new one
// read from the raw shapefile under `dataDir` (and written to `interDir` when that is set).
export function loadVworld({ cfg, proj, dataDir, interDir, log = () => {} }) {
  const window = windowOfRegions(cfg, proj);
  const xp = interDir ? path.join(interDir, EXTRACT_NAME) : null;
  if (xp && fs.existsSync(xp)) {
    const x = JSON.parse(fs.readFileSync(xp, 'utf8'));
    const w = x.window;
    if (x.extract_version === EXTRACT_VERSION && Array.isArray(w) && w[0] <= window[0] && w[1] <= window[1] && w[2] >= window[2] && w[3] >= window[3]) return x;
    log(`  ${EXTRACT_NAME} does not cover the regions any more: reading the shapefile again`);
  }
  const files = findShapefile(path.join(dataDir, VWORLD_REL_DIR));
  if (!files) throw new Error(`V-World buildings not found: no ${xp ?? EXTRACT_NAME} and no shapefile in ${path.join(dataDir, VWORLD_REL_DIR)} (unzip busan_gis_buildings_*.zip there)`);
  log(`  reading ${files.shp} (this takes a while)`);
  const x = extractVworld(files, window);
  if (xp) { fs.mkdirSync(path.dirname(xp), { recursive: true }); fs.writeFileSync(xp, stableJson(x) + '\n'); }
  return x;
}

// Extract -> outlines in lon/lat: [{rec, id, use_code, levels, basement, height_cm, geometry:[{lon,lat},...]}],
// one entry per building (its largest ring; courtyards are ignored), sorted by record number.
export function vworldOutlines(extract) {
  const tm = makeTm(extract.crs);
  const out = [];
  for (const b of extract.buildings) {
    let best = null, bestA = 0;
    for (const r of b.rings) {
      let a2 = 0;
      for (let i = 0; i < r.length - 1; i++) a2 += r[i][0] * r[i + 1][1] - r[i + 1][0] * r[i][1];
      if (Math.abs(a2) > bestA) { bestA = Math.abs(a2); best = r; }
    }
    if (!best || best.length < 4) continue;
    out.push({ rec: b.rec, id: b.id, use_code: b.use_code, levels: b.levels, basement: b.basement, height_cm: b.height_cm, geometry: best.map(p => { const [lon, lat] = tm.inverse(p[0], p[1]); return { lon, lat }; }) });
  }
  return out.sort((a, b) => a.rec - b.rec);
}
