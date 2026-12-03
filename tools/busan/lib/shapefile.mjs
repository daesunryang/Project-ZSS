// Minimal ESRI shapefile reading (polygons + dBASE III attributes). Plain node, no dependencies.
// The files are data from outside: every length is checked before it is used, nothing is executed.
import fs from 'node:fs';

const POLYGON_TYPES = new Set([5, 15, 25]); // Polygon, PolygonZ, PolygonM: the XY part is the same

// Calls onShape({index, bbox:[xmin,ymin,xmax,ymax], rings:[[[x,y],...],...]}) for every polygon record whose
// bounding box touches `window` ([xmin,ymin,xmax,ymax], file coordinates). `index` is the 0-based record
// number (the row of the .dbf). Returns {records, shapeType, bbox}.
export function scanPolygons(shpPath, window, onShape) {
  const buf = fs.readFileSync(shpPath);
  if (buf.length < 100 || buf.readInt32BE(0) !== 9994) throw new Error('not a shapefile: ' + shpPath);
  const fileLen = buf.readInt32BE(24) * 2;
  if (fileLen > buf.length) throw new Error('shapefile is truncated: ' + shpPath);
  const shapeType = buf.readInt32LE(32);
  if (!POLYGON_TYPES.has(shapeType)) throw new Error('shapefile holds no polygons (type ' + shapeType + ')');
  const bbox = [buf.readDoubleLE(36), buf.readDoubleLE(44), buf.readDoubleLE(52), buf.readDoubleLE(60)];
  let p = 100, index = 0;
  while (p + 8 <= fileLen) {
    const len = buf.readInt32BE(p + 4) * 2, c = p + 8;
    if (len < 4 || c + len > fileLen) throw new Error(`shapefile record ${index} has a bad length`);
    const type = buf.readInt32LE(c);
    if (type !== 0) {
      if (!POLYGON_TYPES.has(type) || len < 44) throw new Error(`shapefile record ${index} is not a polygon`);
      const bb = [buf.readDoubleLE(c + 4), buf.readDoubleLE(c + 12), buf.readDoubleLE(c + 20), buf.readDoubleLE(c + 28)];
      if (bb[2] >= window[0] && bb[0] <= window[2] && bb[3] >= window[1] && bb[1] <= window[3]) {
        const nParts = buf.readInt32LE(c + 36), nPoints = buf.readInt32LE(c + 40);
        if (nParts < 1 || nPoints < 3 || nParts > nPoints || 44 + nParts * 4 + nPoints * 16 > len) throw new Error(`shapefile record ${index} has bad counts`);
        const starts = [];
        for (let i = 0; i < nParts; i++) starts.push(buf.readInt32LE(c + 44 + i * 4));
        starts.push(nPoints);
        const base = c + 44 + nParts * 4, rings = [];
        for (let i = 0; i < nParts; i++) {
          if (!(starts[i] >= 0 && starts[i] < starts[i + 1] && starts[i + 1] <= nPoints)) throw new Error(`shapefile record ${index} has bad part offsets`);
          const ring = [];
          for (let k = starts[i]; k < starts[i + 1]; k++) ring.push([buf.readDoubleLE(base + k * 16), buf.readDoubleLE(base + k * 16 + 8)]);
          rings.push(ring);
        }
        onShape({ index, bbox: bb, rings });
      }
    }
    p = c + len; index++;
  }
  return { records: index, shapeType, bbox };
}

// Opens a .dbf. `encoding` is a TextDecoder label (from the .cpg file). row(i) returns {FIELD: 'trimmed text'}.
export function openDbf(dbfPath, encoding) {
  const fd = fs.openSync(dbfPath, 'r');
  const head = Buffer.alloc(32);
  fs.readSync(fd, head, 0, 32, 0);
  const count = head.readUInt32LE(4), headerLen = head.readUInt16LE(8), recordLen = head.readUInt16LE(10);
  if (headerLen < 65 || recordLen < 2 || headerLen > 1 << 20) { fs.closeSync(fd); throw new Error('bad dbf header: ' + dbfPath); }
  const fb = Buffer.alloc(headerLen - 32);
  fs.readSync(fd, fb, 0, fb.length, 32);
  const fields = [];
  let off = 1;
  for (let i = 0; i + 32 <= fb.length && fb[i] !== 0x0d; i += 32) {
    const name = fb.toString('latin1', i, i + 11).replace(/\0[\s\S]*$/, '');
    fields.push({ name, type: String.fromCharCode(fb[i + 11]), length: fb[i + 16], offset: off });
    off += fb[i + 16];
  }
  if (off !== recordLen) { fs.closeSync(fd); throw new Error('dbf field lengths do not add up to the record length'); }
  const size = fs.fstatSync(fd).size;
  if (headerLen + count * recordLen > size) { fs.closeSync(fd); throw new Error('dbf is truncated: ' + dbfPath); }
  const dec = new TextDecoder(encoding, { fatal: false });
  const rec = Buffer.alloc(recordLen);
  return {
    count, fields,
    row(i) {
      if (!(Number.isInteger(i) && i >= 0 && i < count)) throw new Error('dbf row out of range: ' + i);
      fs.readSync(fd, rec, 0, recordLen, headerLen + i * recordLen);
      const out = {};
      for (const f of fields) out[f.name] = dec.decode(rec.subarray(f.offset, f.offset + f.length)).replace(/\0/g, '').trim();
      return out;
    },
    close() { fs.closeSync(fd); },
  };
}
