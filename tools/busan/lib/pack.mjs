// LHMP v1 encoder (see notes/busan-phase0.md §3.2). Little-endian, integers only.
import { CELL } from './convert.mjs';

const SECTION_ORDER = ['HGT1', 'CELL', 'TILE', 'BLDG', 'LOTS'];
// CELL record: i16 cx, i16 cz, u8 flags, u8 0, u32 offset, u32 length. The field list of the spec adds up
// to 14 bytes (the spec text says "12"); the field list is what is written.
export const CELL_RECORD_BYTES = 14;

function rleCell(tiles, W, bx, bz) {
  const out = [];
  let prev = -1, run = 0;
  for (let z = 0; z < CELL; z++) for (let x = 0; x < CELL; x++) {
    const v = tiles[bx + x + (bz + z) * W];
    if (v === prev && run < 255) run++;
    else { if (run) out.push(run, prev); prev = v; run = 1; }
  }
  out.push(run, prev);
  return Buffer.from(out);
}

export function headerJson(cfg, model, sources) {
  const r = model.region, j = JSON.stringify;
  const walk = (r.cell_max[0] - r.cell_min[0] + 1) * (r.cell_max[1] - r.cell_min[1] + 1);
  const p = cfg.projection;
  return '{' +
    `"map_id":${j(cfg.map_id)},"region_id":${j(r.id)},"content_version":${j(r.content_version)},` +
    `"projection":{"kind":${j(p.kind)},"lat0":${j(p.lat0)},"lon0":${j(p.lon0)},"radius_m":${j(p.radius_m)}},` +
    `"cell_size_m":${j(cfg.cell_size_m)},"tile_m":${j(cfg.tile_m)},` +
    `"cell_min":${j(r.cell_min)},"cell_max":${j(r.cell_max)},"margin_cells":${j(r.margin_cells)},` +
    `"height":{"lattice_m":${j(model.lattice.step)},"unit":"cm","origin_tile":${j(model.origin)},"size":${j(model.lattice.size)}},` +
    `"spawns":${j(model.spawns)},` +
    `"sources":[${sources.map(s => `{"file":${j(s.file)},"sha256":${j(s.sha256)},"license":${j(s.license)}}`).join(',')}],` +
    `"counts":{"cells":${walk},"buildings":${model.buildings.length},"lots":${model.lots.length}}` +
    '}';
}

export function encodePack(cfg, model, sources) {
  const r = model.region, m = r.margin_cells;
  const [W] = model.size, [ncx, ncz] = model.cellCount, [cx0, cz0] = model.cellOrigin;

  const hgt = Buffer.alloc(model.lattice.data.length * 2);
  for (let i = 0; i < model.lattice.data.length; i++) hgt.writeUInt16LE(model.lattice.data[i], i * 2);

  const cellBuf = Buffer.alloc(4 + ncx * ncz * CELL_RECORD_BYTES);
  cellBuf.writeUInt32LE(ncx * ncz, 0);
  const chunks = [];
  let off = 0, n = 0;
  for (let cz = 0; cz < ncz; cz++) for (let cx = 0; cx < ncx; cx++) {
    const rle = rleCell(model.tiles, W, cx * CELL, cz * CELL);
    const walk = cx >= m && cx < ncx - m && cz >= m && cz < ncz - m;
    let allWater = true;
    for (let k = 1; k < rle.length; k += 2) if (((rle[k] >> 3) & 3) !== 1) { allWater = false; break; }
    const p = 4 + n * CELL_RECORD_BYTES;
    cellBuf.writeInt16LE(cx0 + cx, p); cellBuf.writeInt16LE(cz0 + cz, p + 2);
    cellBuf.writeUInt8((walk ? 1 : 4) | (allWater ? 2 : 0), p + 4); cellBuf.writeUInt8(0, p + 5);
    cellBuf.writeUInt32LE(off, p + 6); cellBuf.writeUInt32LE(rle.length, p + 10);
    chunks.push(rle); off += rle.length; n++;
  }
  const tile = Buffer.concat(chunks);

  const bl = Buffer.alloc(4 + model.buildings.length * 16);
  bl.writeUInt32LE(model.buildings.length, 0);
  model.buildings.forEach((b, i) => {
    const p = 4 + i * 16;
    bl.writeInt32LE(b.x, p); bl.writeInt32LE(b.z, p + 4);
    bl.writeUInt8(b.w, p + 8); bl.writeUInt8(b.d, p + 9); bl.writeUInt8(b.kind, p + 10); bl.writeUInt8(b.levels, p + 11);
    bl.writeUInt8(b.sides, p + 12); bl.writeUInt8(b.basement, p + 13); bl.writeUInt16LE(b.use, p + 14);
  });
  const lt = Buffer.alloc(4 + model.lots.length * 12);
  lt.writeUInt32LE(model.lots.length, 0);
  model.lots.forEach((l, i) => {
    const p = 4 + i * 12;
    lt.writeInt32LE(l.x, p); lt.writeInt32LE(l.z, p + 4);
    lt.writeUInt8(l.w, p + 8); lt.writeUInt8(l.d, p + 9); lt.writeUInt8(l.zone, p + 10); lt.writeUInt8(l.sides, p + 11);
  });

  const header = Buffer.from(headerJson(cfg, model, sources), 'utf8');
  const head = Buffer.alloc(12);
  head.write('LHMP', 0, 'latin1'); head.writeUInt16LE(cfg.format_version, 4); head.writeUInt16LE(0, 6); head.writeUInt32LE(header.length, 8);
  const parts = [head, header];
  const secs = { HGT1: hgt, CELL: cellBuf, TILE: tile, BLDG: bl, LOTS: lt };
  for (const tag of SECTION_ORDER) {
    const t = Buffer.alloc(8); t.write(tag, 0, 'latin1'); t.writeUInt32LE(secs[tag].length, 4);
    parts.push(t, secs[tag]);
  }
  return Buffer.concat(parts);
}
