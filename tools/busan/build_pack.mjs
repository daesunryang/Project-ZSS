#!/usr/bin/env node
// Busan map-pack converter: OSM (Overpass JSON) + SRTM -> data/maps/busan/<region>.lhmap + index.json
// usage: node tools/busan/build_pack.mjs [--data=<dir>] [--out=<dir>] [--intermediate=<dir>|--no-intermediate] [--region=<id>]
//   --data          raw download folder (default: env BUSAN_DATA_DIR, else <repo>/../Project-ZSS-downloads/busan)
//   --out           pack folder (default: <repo>/data/maps/busan)
//   --intermediate  derived JSON folder, kept outside the repo (default: <data>/intermediate)
//   --region        build one region only (index.json is not rewritten)
import path from 'node:path';
import { findRepoRoot, loadConfig, parseArgs, resolveDataDir } from './lib/common.mjs';
import { buildAll } from './lib/build.mjs';

const args = parseArgs(process.argv.slice(2));
const root = findRepoRoot();
const dataDir = resolveDataDir(args);
const outDir = path.resolve(typeof args.out === 'string' ? args.out : path.join(root, 'data', 'maps', 'busan'));
const interDir = args['no-intermediate'] ? null : path.resolve(typeof args.intermediate === 'string' ? args.intermediate : path.join(dataDir, 'intermediate'));
try {
  console.log(`data: ${dataDir}\nout:  ${outDir}\nintermediate: ${interDir ?? '(off)'}`);
  const results = buildAll({ cfg: loadConfig(), dataDir, outDir, interDir, only: typeof args.region === 'string' ? args.region : null, log: console.log });
  for (const r of results) {
    const s = r.summary;
    console.log(`${r.region.id}: ${r.bytes} bytes sha256 ${r.sha256}`);
    console.log(`  cells ${s.cells_walkable} (+margin = ${s.cells_total}), buildings ${s.buildings}, lots ${s.lots} (max ${s.max_lots_per_cell}/cell, densest ${s.densest_cell_lot_pieces} pieces), water tiles ${s.water.water}, bridge ${s.water.bridge}, steps ${s.surface.steps}, spawns ${s.spawns}, height ${s.height_cm[0]}..${s.height_cm[1]} cm`);
  }
} catch (e) {
  console.error('build failed: ' + e.message);
  process.exit(1);
}
