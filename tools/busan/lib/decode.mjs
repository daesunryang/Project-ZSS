// LHMP v1 decoder. Shares no code with the encoder (lib/pack.mjs): used by selftest and render_preview.
export function decodePack(buf) {
  const errors = [];
  if (buf.toString('latin1', 0, 4) !== 'LHMP') throw new Error('bad magic');
  const version = buf.readUInt16LE(4), reserved = buf.readUInt16LE(6), headerLen = buf.readUInt32LE(8);
  const headerText = buf.toString('utf8', 12, 12 + headerLen);
  const header = JSON.parse(headerText);
  let p = 12 + headerLen;
  const sections = [];
  while (p < buf.length) {
    if (p + 8 > buf.length) { errors.push('truncated section header'); break; }
    const tag = buf.toString('latin1', p, p + 4), len = buf.readUInt32LE(p + 4);
    if (p + 8 + len > buf.length) { errors.push('truncated section ' + tag); break; }
    sections.push({ tag, data: buf.subarray(p + 8, p + 8 + len) });
    p += 8 + len;
  }
  const sec = Object.fromEntries(sections.map(s => [s.tag, s.data]));
  const out = { version, reserved, header, headerText, sectionOrder: sections.map(s => s.tag), errors };
  for (const t of ['HGT1', 'CELL', 'TILE', 'BLDG', 'LOTS']) if (!sec[t]) throw new Error('missing section ' + t);

  const [lw, lh] = header.height.size;
  out.hgtBytes = sec.HGT1.length;
  out.heights = new Uint16Array(lw * lh);
  for (let i = 0; i < lw * lh && i * 2 + 1 < sec.HGT1.length; i++) out.heights[i] = sec.HGT1.readUInt16LE(i * 2);

  const c = sec.CELL, n = c.readUInt32LE(0);
  out.cellBytes = c.length;
  out.cells = [];
  for (let i = 0; i < n; i++) {
    const q = 4 + i * 14;
    const cell = { cx: c.readInt16LE(q), cz: c.readInt16LE(q + 2), flags: c.readUInt8(q + 4), pad: c.readUInt8(q + 5), offset: c.readUInt32LE(q + 6), length: c.readUInt32LE(q + 10) };
    const t = new Uint8Array(2500);
    let k = 0, bad = cell.offset + cell.length > sec.TILE.length || (cell.length & 1) === 1;
    for (let r = cell.offset; !bad && r < cell.offset + cell.length; r += 2) {
      const cnt = sec.TILE[r], v = sec.TILE[r + 1];
      if (cnt < 1 || k + cnt > 2500) { bad = true; break; }
      t.fill(v, k, k + cnt); k += cnt;
    }
    cell.rleOk = !bad && k === 2500;
    cell.tiles = t;
    out.cells.push(cell);
  }
  out.tileBytes = sec.TILE.length;

  const b = sec.BLDG, nb = b.readUInt32LE(0);
  out.bldgBytes = b.length;
  out.buildings = [];
  for (let i = 0; i < nb; i++) {
    const q = 4 + i * 16;
    out.buildings.push({ x: b.readInt32LE(q), z: b.readInt32LE(q + 4), w: b[q + 8], d: b[q + 9], kind: b[q + 10], levels: b[q + 11], sides: b[q + 12], basement: b[q + 13], use: b.readUInt16LE(q + 14) });
  }
  const l = sec.LOTS, nl = l.readUInt32LE(0);
  out.lotsBytes = l.length;
  out.lots = [];
  for (let i = 0; i < nl; i++) {
    const q = 4 + i * 12;
    out.lots.push({ x: l.readInt32LE(q), z: l.readInt32LE(q + 4), w: l[q + 8], d: l[q + 9], zone: l[q + 10], sides: l[q + 11] });
  }
  return out;
}

// Flat tile grid over region + margin, addressed by global tile coordinates.
export function tileGrid(pack) {
  const h = pack.header, m = h.margin_cells;
  const cx0 = h.cell_min[0] - m, cz0 = h.cell_min[1] - m;
  const ncx = h.cell_max[0] - h.cell_min[0] + 1 + 2 * m, ncz = h.cell_max[1] - h.cell_min[1] + 1 + 2 * m;
  const W = ncx * 50, H = ncz * 50, ox = cx0 * 50, oz = cz0 * 50;
  const t = new Uint8Array(W * H), have = new Uint8Array(W * H);
  for (const c of pack.cells) {
    const bx = (c.cx - cx0) * 50, bz = (c.cz - cz0) * 50;
    if (bx < 0 || bz < 0 || bx >= W || bz >= H) continue;
    for (let z = 0; z < 50; z++) for (let x = 0; x < 50; x++) { t[bx + x + (bz + z) * W] = c.tiles[x + z * 50]; have[bx + x + (bz + z) * W] = 1; }
  }
  return {
    W, H, ox, oz, ncx, ncz, cx0, cz0, tiles: t, have,
    wx0: h.cell_min[0] * 50, wz0: h.cell_min[1] * 50, wx1: (h.cell_max[0] + 1) * 50, wz1: (h.cell_max[1] + 1) * 50,
    at(gx, gz) { const x = gx - ox, z = gz - oz; return x < 0 || z < 0 || x >= W || z >= H ? -1 : t[x + z * W]; },
  };
}
