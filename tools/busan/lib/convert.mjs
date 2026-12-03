// OSM (ways, water, land cover) + SRTM (heights) + V-World (buildings) -> one region model
// (tiles, heights, buildings, lots, spawns). Buildings come from V-World only: no OSM building is read.
// Everything here is a pure function of the inputs: no Date, no random, sorted iteration.
import { hash2, makeProjector } from './common.mjs';

export const CELL = 50;
export const SURF = { GROUND: 0, MAJOR: 1, MINOR: 2, ALLEY: 3, FOOT: 4, STEPS: 5, SAND: 6, PAVED: 7 };
export const WATER = { LAND: 0, WATER: 1, BRIDGE: 2 };
export const KIND_NAMES = ['apartment', 'house', 'villa', 'commercial', 'school', 'church', 'warehouse', 'other'];
export const ZONE_NAMES = ['villa', 'detached', 'commercial'];

const SKIP_HIGHWAY = new Set(['proposed', 'construction', 'platform', 'corridor', 'elevator']);
// highway value -> [surface class, default width in tiles]
const ROAD_CLASS = {
  motorway: [1, 20], trunk: [1, 20], primary: [1, 20], secondary: [1, 14],
  tertiary: [2, 10], residential: [2, 6], unclassified: [2, 6], road: [2, 6], busway: [2, 6],
  living_street: [3, 4], service: [3, 4],
  footway: [4, 2], path: [4, 2], pedestrian: [4, 2], track: [4, 2], cycleway: [4, 2], bridleway: [4, 2],
  steps: [5, 2],
};
// V-World use code (AL_D010 column A8, "건축물용도코드"): the first two digits name the group.
// The Busan file only carries group codes (01000, 02000, ...), so flats and villas are told apart by storeys.
const KIND_BY_USE_GROUP = {
  3: 3, 4: 3, 5: 3, 7: 3, 9: 3, 13: 3, 14: 3, 15: 3, 16: 3, 27: 3,
  6: 5,
  10: 4, 11: 4, 12: 4,
  17: 6, 18: 6, 19: 6, 20: 6, 21: 6, 22: 6, 30: 6,
};
const DEFAULT_LEVELS = [15, 2, 4, 4, 4, 2, 1, 3];

// Pack kind of a V-World building. `levels` 0 = not known, `area` in m2.
export function kindOfUse(useCode, levels, area) {
  if (useCode === '') return area < RULES.unlisted_house_area ? 1 : 7;
  if (/^Z3[0-9]{3}$/.test(useCode)) return useCode.startsWith('Z34') ? 5 : 3;
  if (!/^[0-9]{5}$/.test(useCode)) return 7;
  const group = Number(useCode.slice(0, 2));
  if (group === 1) return levels >= RULES.villa_levels_from ? 2 : 1;
  if (group === 2) return levels >= RULES.apartment_levels_from ? 0 : 2;
  if (group === 4 && useCode.startsWith('042')) return 5;
  return KIND_BY_USE_GROUP[group] ?? 7;
}

// The u16 use code a pack keeps for a building: the five digits as a number, 0 for none or a letter code.
export function useNumber(useCode) {
  return /^[0-9]{5}$/.test(useCode) ? Number(useCode) : 0;
}
const FOREST_TAGS = [['natural', ['wood']], ['landuse', ['forest']]];
const GRASS_TAGS = [['leisure', ['park', 'garden', 'pitch', 'playground']],
  ['landuse', ['grass', 'meadow', 'recreation_ground', 'cemetery']], ['natural', ['grassland']]];

const LOT_ORDERS = [
  [[16, 12], [12, 16], [14, 10], [10, 14], [12, 12], [10, 10], [9, 9], [8, 8]],
  [[12, 16], [16, 12], [10, 14], [14, 10], [12, 12], [10, 10], [9, 9], [8, 8]],
  [[14, 10], [10, 14], [12, 12], [16, 12], [12, 16], [10, 10], [9, 9], [8, 8]],
  [[12, 12], [14, 10], [10, 14], [10, 10], [9, 9], [8, 8]],
];

export const RULES = {
  smooth_radius: 2, smooth_passes: 3, steps_slope: 0.20, lot_slope: 0.35,
  street_reach: 6, commercial_major_reach: 8, commercial_minor_reach: 4, wide_minor_width: 10,
  spawn_edge: 12, spawn_spacing: 20, spawn_max: 8, building_min: 4, building_max: 80, lot_min: 8,
  // real buildings (V-World)
  levels_max: 60, basement_max: 15, metres_per_level: 3,
  apartment_levels_from: 5, villa_levels_from: 3, unlisted_house_area: 150,
  region_inset: 1,          // free tiles between a building and the edge of its region's walkable cells
  buildings_keep_ways: true, // a building never covers an alley, footpath or steps tile either
};

function hasTag(tags, table) {
  for (const [k, vals] of table) if (tags[k] !== undefined && vals.includes(tags[k])) return true;
  return false;
}

export function roadSpec(tags) {
  let hw = tags.highway;
  if (!hw || SKIP_HIGHWAY.has(hw)) return null;
  if (tags.tunnel === 'yes' || tags.tunnel === 'building_passage') return null;
  if (tags.area === 'yes') return null;
  let link = false;
  if (hw.endsWith('_link')) { link = true; hw = hw.slice(0, -5); }
  const rc = ROAD_CLASS[hw];
  if (!rc) return null;
  let width = rc[1];
  if (link) width = Math.max(6, Math.round(width * 2 / 3));
  const lanes = parseInt(tags.lanes, 10);
  if (Number.isFinite(lanes) && lanes > 0) width = lanes * 3 + 4;
  const wt = parseFloat(tags.width);
  if (Number.isFinite(wt) && wt > 0) width = Math.max(2, Math.round(wt));
  return { cls: rc[0], width };
}

function convexHull(pts) {
  const p = pts.map(q => [q[0], q[1]]).sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const cross = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  const lo = [];
  for (const q of p) { while (lo.length >= 2 && cross(lo[lo.length - 2], lo[lo.length - 1], q) <= 0) lo.pop(); lo.push(q); }
  const up = [];
  for (let i = p.length - 1; i >= 0; i--) { const q = p[i]; while (up.length >= 2 && cross(up[up.length - 2], up[up.length - 1], q) <= 0) up.pop(); up.push(q); }
  lo.pop(); up.pop();
  return lo.concat(up);
}

// Axis-aligned rectangle fitted to a building outline. Returns {cx,cz,w,d,mode} in metres (floats).
export function fitRect(pts) {
  let a2 = 0, sx = 0, sz = 0, minx = Infinity, maxx = -Infinity, minz = Infinity, maxz = -Infinity;
  for (let i = 0; i < pts.length - 1; i++) {
    const [x0, z0] = pts[i], [x1, z1] = pts[i + 1];
    const c = x0 * z1 - x1 * z0;
    a2 += c; sx += (x0 + x1) * c; sz += (z0 + z1) * c;
  }
  for (const [x, z] of pts) { if (x < minx) minx = x; if (x > maxx) maxx = x; if (z < minz) minz = z; if (z > maxz) maxz = z; }
  const area = Math.abs(a2) / 2;
  if (!(area >= 1)) return null;
  const cx = sx / (3 * a2), cz = sz / (3 * a2);
  const hull = convexHull(pts);
  let best = null;
  for (let i = 0; i < hull.length; i++) {
    const p = hull[i], q = hull[(i + 1) % hull.length];
    const ex = q[0] - p[0], ez = q[1] - p[1];
    const len = Math.hypot(ex, ez);
    if (len < 1e-9) continue;
    const ux = ex / len, uz = ez / len;
    let u0 = Infinity, u1 = -Infinity, v0 = Infinity, v1 = -Infinity;
    for (const h of hull) {
      const u = h[0] * ux + h[1] * uz, v = -h[0] * uz + h[1] * ux;
      if (u < u0) u0 = u; if (u > u1) u1 = u; if (v < v0) v0 = v; if (v > v1) v1 = v;
    }
    const ar = (u1 - u0) * (v1 - v0);
    if (!best || ar < best.ar - 1e-9) best = { ar, lu: u1 - u0, lv: v1 - v0, ux, uz };
  }
  if (best) {
    let ang = Math.atan2(best.uz, best.ux) * 180 / Math.PI;
    ang = ((ang % 180) + 180) % 180;
    if (ang <= 15 || ang >= 165) return { cx, cz, w: best.lu, d: best.lv, mode: 'obb', area };
    if (ang >= 75 && ang <= 105) return { cx, cz, w: best.lv, d: best.lu, mode: 'obb', area };
  }
  const bw = Math.max(maxx - minx, 1e-6), bd = Math.max(maxz - minz, 1e-6);
  const r = bw / bd;
  return { cx, cz, w: Math.sqrt(area * r), d: Math.sqrt(area / r), mode: 'area', area };
}

export function convertRegion(cfg, region, inputs) {
  const proj = makeProjector(cfg.projection);
  const L = cfg.height_lattice_m;
  const m = region.margin_cells;
  const cx0 = region.cell_min[0] - m, cz0 = region.cell_min[1] - m;
  const ncx = region.cell_max[0] - region.cell_min[0] + 1 + 2 * m;
  const ncz = region.cell_max[1] - region.cell_min[1] + 1 + 2 * m;
  const AX = cx0 * CELL, AZ = cz0 * CELL, W = ncx * CELL, H = ncz * CELL, N = W * H;
  // walkable rectangle in local tile coordinates [wx0,wx1) x [wz0,wz1)
  const wx0 = m * CELL, wz0 = m * CELL, wx1 = W - m * CELL, wz1 = H - m * CELL;
  const warnings = [];

  const surf = new Uint8Array(N), water = new Uint8Array(N), veg = new Uint8Array(N), wideMinor = new Uint8Array(N);

  // ---- geometry helpers (local metre coordinates: x - AX, z - AZ) ----
  const toLocal = g => g.map(p => [proj.x(p.lon) - AX, proj.z(p.lat) - AZ]);
  const bboxOf = pts => {
    let a = Infinity, b = -Infinity, c = Infinity, d = -Infinity;
    for (const [x, z] of pts) { if (x < a) a = x; if (x > b) b = x; if (z < c) c = z; if (z > d) d = z; }
    return [a, b, c, d];
  };
  const nearArea = (bb, pad) => bb[1] >= -pad && bb[0] <= W + pad && bb[3] >= -pad && bb[2] <= H + pad;
  const isClosed = g => g.length >= 4 && g[0].lat === g[g.length - 1].lat && g[0].lon === g[g.length - 1].lon;

  function paintCapsule(ax, az, bx, bz, r, fn) {
    const x0 = Math.max(0, Math.floor(Math.min(ax, bx) - r)), x1 = Math.min(W - 1, Math.floor(Math.max(ax, bx) + r));
    const z0 = Math.max(0, Math.floor(Math.min(az, bz) - r)), z1 = Math.min(H - 1, Math.floor(Math.max(az, bz) + r));
    if (x0 > x1 || z0 > z1) return;
    const dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz, r2 = r * r;
    for (let tz = z0; tz <= z1; tz++) for (let tx = x0; tx <= x1; tx++) {
      const px = tx + 0.5 - ax, pz = tz + 0.5 - az;
      let t = l2 > 0 ? (px * dx + pz * dz) / l2 : 0;
      if (t < 0) t = 0; else if (t > 1) t = 1;
      const qx = px - t * dx, qz = pz - t * dz;
      if (qx * qx + qz * qz <= r2) fn(tx + tz * W);
    }
  }
  function paintLine(pts, r, fn) { for (let i = 0; i < pts.length - 1; i++) paintCapsule(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], r, fn); }
  function fillPoly(pts, fn) {
    const bb = bboxOf(pts);
    const z0 = Math.max(0, Math.floor(bb[2])), z1 = Math.min(H - 1, Math.floor(bb[3]));
    const xs = [];
    for (let tz = z0; tz <= z1; tz++) {
      const zc = tz + 0.5; xs.length = 0;
      for (let i = 0; i < pts.length - 1; i++) {
        const [xa, za] = pts[i], [xb, zb] = pts[i + 1];
        if ((za <= zc && zb > zc) || (zb <= zc && za > zc)) xs.push(xa + (zc - za) / (zb - za) * (xb - xa));
      }
      xs.sort((a, b) => a - b);
      for (let k = 0; k + 1 < xs.length; k += 2) {
        const a = Math.max(0, Math.ceil(xs[k] - 0.5)), b = Math.min(W - 1, Math.ceil(xs[k + 1] - 0.5) - 1);
        for (let tx = a; tx <= b; tx++) fn(tx + tz * W);
      }
    }
  }

  // ---- collect ways (sorted by OSM id) ----
  const ways = inputs.roads.filter(e => e.type === 'way' && e.geometry && e.tags).sort((a, b) => a.id - b.id);
  const skippedRelations = inputs.roads.filter(e => e.type === 'relation').length;
  const local = [];
  for (const e of ways) {
    const pts = toLocal(e.geometry);
    const bb = bboxOf(pts);
    if (!nearArea(bb, 64)) continue;
    local.push({ id: e.id, tags: e.tags, pts, closed: isClosed(e.geometry) });
  }

  // ---- height lattice (pure function of global lattice coordinates before the sea step) ----
  const LW = W / L + 1, LH = H / L + 1;
  const PAD = RULES.smooth_radius * RULES.smooth_passes + 2;
  const PW = LW + 2 * PAD, PH = LH + 2 * PAD;
  let hf = new Float64Array(PW * PH);
  {
    const dem = inputs.dem, DN = 3601;
    const s = (r, c) => { const v = dem.readInt16BE((r * DN + c) * 2); return v === -32768 ? 0 : v; };
    for (let j = 0; j < PH; j++) for (let i = 0; i < PW; i++) {
      const gx = AX + (i - PAD) * L, gz = AZ + (j - PAD) * L;
      let row = (36 - proj.lat(gz)) * 3600, col = (proj.lon(gx) - 129) * 3600;
      row = Math.min(Math.max(row, 0), DN - 1.000001); col = Math.min(Math.max(col, 0), DN - 1.000001);
      const r0 = Math.floor(row), c0 = Math.floor(col), fr = row - r0, fc = col - c0;
      hf[i + j * PW] = (s(r0, c0) * (1 - fc) + s(r0, c0 + 1) * fc) * (1 - fr) + (s(r0 + 1, c0) * (1 - fc) + s(r0 + 1, c0 + 1) * fc) * fr;
    }
    const R = RULES.smooth_radius, K = 2 * R + 1;
    for (let pass = 0; pass < RULES.smooth_passes; pass++) {
      const t = new Float64Array(PW * PH);
      for (let j = 0; j < PH; j++) for (let i = 0; i < PW; i++) {
        let sum = 0;
        for (let d = -R; d <= R; d++) sum += hf[Math.min(PW - 1, Math.max(0, i + d)) + j * PW];
        t[i + j * PW] = sum / K;
      }
      const o = new Float64Array(PW * PH);
      for (let j = 0; j < PH; j++) for (let i = 0; i < PW; i++) {
        let sum = 0;
        for (let d = -R; d <= R; d++) sum += t[i + Math.min(PH - 1, Math.max(0, j + d)) * PW];
        o[i + j * PW] = sum / K;
      }
      hf = o;
    }
  }

  // ---- sea from coastline ----
  const coast = local.filter(w => w.tags.natural === 'coastline');
  const waterInfo = { coast_ways: coast.length, components: 0, water_components: 0, conflict_components: 0 };
  if (coast.length) {
    const barrier = new Uint8Array(N);
    for (const w of coast) paintLine(w.pts, 0.7072, i => { barrier[i] = 1; });
    const seedW = [], seedL = [];
    for (const w of coast) for (let i = 0; i < w.pts.length - 1; i++) {
      const [ax, az] = w.pts[i], [bx, bz] = w.pts[i + 1];
      const dx = bx - ax, dz = bz - az, len = Math.hypot(dx, dz);
      if (len < 0.5) continue;
      const nx = -dz / len, nz = dx / len; // right-hand side of the way direction (x east, z south)
      const n = Math.max(1, Math.floor(len / 2));
      for (let k = 0; k < n; k++) {
        const t = (k + 0.5) / n, px = ax + dx * t, pz = az + dz * t;
        for (const [sgn, arr] of [[1, seedW], [-1, seedL]]) {
          const tx = Math.floor(px + sgn * nx * 1.6), tz = Math.floor(pz + sgn * nz * 1.6);
          if (tx < 0 || tz < 0 || tx >= W || tz >= H) continue;
          const idx = tx + tz * W;
          if (!barrier[idx]) arr.push(idx);
        }
      }
    }
    const label = new Int32Array(N).fill(-1);
    const stack = new Int32Array(N);
    let nc = 0;
    for (let s0 = 0; s0 < N; s0++) {
      if (barrier[s0] || label[s0] >= 0) continue;
      let sp = 0; stack[sp++] = s0; label[s0] = nc;
      while (sp) {
        const i = stack[--sp], x = i % W, z = (i - x) / W;
        if (x > 0 && !barrier[i - 1] && label[i - 1] < 0) { label[i - 1] = nc; stack[sp++] = i - 1; }
        if (x < W - 1 && !barrier[i + 1] && label[i + 1] < 0) { label[i + 1] = nc; stack[sp++] = i + 1; }
        if (z > 0 && !barrier[i - W] && label[i - W] < 0) { label[i - W] = nc; stack[sp++] = i - W; }
        if (z < H - 1 && !barrier[i + W] && label[i + W] < 0) { label[i + W] = nc; stack[sp++] = i + W; }
      }
      nc++;
    }
    const vw = new Int32Array(nc), vl = new Int32Array(nc);
    for (const i of seedW) vw[label[i]]++;
    for (const i of seedL) vl[label[i]]++;
    const isW = new Uint8Array(nc);
    for (let c = 0; c < nc; c++) {
      if (vw[c] > vl[c]) { isW[c] = 1; waterInfo.water_components++; }
      if (vw[c] > 0 && vl[c] > 0) {
        // a few seeds landing across a sharp corner are normal; warn only when the vote is close
        if (Math.min(vw[c], vl[c]) * 5 > Math.max(vw[c], vl[c])) {
          waterInfo.conflict_components++;
          warnings.push(`coast component ${c}: close vote water ${vw[c]} / land ${vl[c]}`);
        }
      }
    }
    waterInfo.components = nc;
    for (let i = 0; i < N; i++) if (!barrier[i] && isW[label[i]]) water[i] = WATER.WATER;
  }
  for (const w of local) if (w.closed && w.tags.natural === 'water') fillPoly(w.pts, i => { water[i] = WATER.WATER; });

  // ---- base surfaces: beach, pier/breakwater ----
  for (const w of local) if (w.closed && w.tags.natural === 'beach') fillPoly(w.pts, i => { surf[i] = SURF.SAND; });
  for (const w of local) {
    const mm = w.tags.man_made;
    if (mm !== 'pier' && mm !== 'breakwater') continue;
    const set = i => { surf[i] = SURF.PAVED; water[i] = WATER.LAND; };
    if (w.closed) fillPoly(w.pts, set);
    else {
      const wt = parseFloat(w.tags.width);
      paintLine(w.pts, (Number.isFinite(wt) && wt > 0 ? Math.max(2, Math.round(wt)) : 4) / 2, set);
    }
  }

  // ---- roads ----
  const roads = [];
  for (const w of local) {
    if (w.tags.highway === undefined) continue;
    const spec = roadSpec(w.tags);
    if (!spec) continue;
    roads.push({ id: w.id, highway: w.tags.highway, cls: spec.cls, width: spec.width, pts: w.pts });
  }
  for (const r of roads) {
    if (r.cls > 4) continue;
    const wide = r.cls === 2 && r.width >= RULES.wide_minor_width;
    paintLine(r.pts, r.width / 2, i => {
      const c = surf[i];
      if (c === 0 || c > 4 || r.cls < c) surf[i] = r.cls;
      if (wide) wideMinor[i] = 1;
    });
  }
  for (const r of roads) {
    if (r.cls !== 5) continue;
    paintLine(r.pts, r.width / 2, i => { if (surf[i] === SURF.GROUND || surf[i] === SURF.FOOT) surf[i] = SURF.STEPS; });
  }
  for (let i = 0; i < N; i++) if (water[i] === WATER.WATER && surf[i] >= 1 && surf[i] <= 5) water[i] = WATER.BRIDGE;

  // ---- final heights (cm) ----
  const hgt = new Uint16Array(LW * LH);
  for (let j = 0; j < LH; j++) for (let i = 0; i < LW; i++) {
    let v = Math.round(hf[(i + PAD) + (j + PAD) * PW] * 100);
    const lx = i * L, lz = j * L;
    let any = false, allWater = true;
    for (let dz = -1; dz <= 0; dz++) for (let dx = -1; dx <= 0; dx++) {
      const tx = lx + dx, tz = lz + dz;
      if (tx < 0 || tz < 0 || tx >= W || tz >= H) continue;
      any = true;
      if (water[tx + tz * W] === WATER.LAND) allWater = false;
    }
    if (any && allWater) v = 0;
    hgt[i + j * LW] = Math.min(65535, Math.max(0, v));
  }
  const heightAt = (x, z) => { // metres, bilinear on the final lattice, local coordinates
    let fx = Math.min(Math.max(x / L, 0), LW - 1.000001), fz = Math.min(Math.max(z / L, 0), LH - 1.000001);
    const i = Math.floor(fx), j = Math.floor(fz); fx -= i; fz -= j;
    return ((hgt[i + j * LW] * (1 - fx) + hgt[i + 1 + j * LW] * fx) * (1 - fz) + (hgt[i + (j + 1) * LW] * (1 - fx) + hgt[i + 1 + (j + 1) * LW] * fx) * fz) / 100;
  };
  // steep lattice squares: slope > 35% along an edge or a diagonal of the 5 m square containing the tile
  const SQW = W / L, SQH = H / L;
  const steepSq = new Uint8Array(SQW * SQH);
  {
    const edge = RULES.lot_slope * L * 100, diag2 = 2 * edge * edge;
    for (let j = 0; j < SQH; j++) for (let i = 0; i < SQW; i++) {
      const a = hgt[i + j * LW], b = hgt[i + 1 + j * LW], c = hgt[i + (j + 1) * LW], d = hgt[i + 1 + (j + 1) * LW];
      const e = Math.max(Math.abs(b - a), Math.abs(d - c), Math.abs(c - a), Math.abs(d - b));
      const g = Math.max(Math.abs(d - a), Math.abs(c - b));
      if (e > edge || g * g > diag2) steepSq[i + j * SQW] = 1;
    }
  }
  const isSteep = (tx, tz) => steepSq[Math.floor(tx / L) + Math.floor(tz / L) * SQW] === 1;

  // ---- steep footpaths -> steps ----
  for (const r of roads) {
    if (r.cls !== 4) continue;
    for (let i = 0; i < r.pts.length - 1; i++) {
      const [ax, az] = r.pts[i], [bx, bz] = r.pts[i + 1];
      const len = Math.hypot(bx - ax, bz - az);
      if (len < 0.01) continue;
      const n = Math.max(1, Math.ceil(len / 6));
      for (let k = 0; k < n; k++) {
        const x0 = ax + (bx - ax) * k / n, z0 = az + (bz - az) * k / n, x1 = ax + (bx - ax) * (k + 1) / n, z1 = az + (bz - az) * (k + 1) / n;
        if (Math.abs(heightAt(x1, z1) - heightAt(x0, z0)) / (len / n) > RULES.steps_slope)
          paintCapsule(x0, z0, x1, z1, r.width / 2, idx => { if (surf[idx] === SURF.FOOT) surf[idx] = SURF.STEPS; });
      }
    }
  }

  // ---- vegetation bits ----
  for (const w of local) {
    if (!w.closed) continue;
    const f = hasTag(w.tags, FOREST_TAGS), g = hasTag(w.tags, GRASS_TAGS);
    if (!f && !g) continue;
    const bit = (f ? 1 : 0) | (g ? 2 : 0);
    fillPoly(w.pts, i => { veg[i] |= bit; });
  }
  for (let i = 0; i < N; i++) if (veg[i] && ((surf[i] >= 1 && surf[i] <= 5) || water[i] !== WATER.LAND)) veg[i] = 0;

  // ---- real buildings ----
  const bforb = new Uint8Array(N); // tiles a building may not cover
  const lastForbidden = RULES.buildings_keep_ways ? SURF.STEPS : SURF.MINOR;
  for (let i = 0; i < N; i++) if ((surf[i] >= SURF.MAJOR && surf[i] <= lastForbidden) || water[i] !== WATER.LAND) bforb[i] = 1;
  // water within one tile also rules a building out (the engine leaves such a building out)
  for (let z = 0; z < H; z++) for (let x = 0; x < W; x++) {
    if (water[x + z * W] === WATER.LAND) continue;
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
      const tx = x + dx, tz = z + dz;
      if (tx >= 0 && tz >= 0 && tx < W && tz < H) bforb[tx + tz * W] = 1;
    }
  }
  const hasSurvey = new Uint8Array(N); // tiles under any V-World outline, kept or not
  const bnear = new Uint8Array(N); // building footprints grown by one tile
  const cands = [];
  const bLog = [];
  const dropped = { outside_region: 0, no_area: 0, small: 0, conflict: 0 };
  let outlinesInArea = 0, shrunk = 0, levelsFromHeight = 0, levelsDefault = 0;
  for (const e of inputs.vworld) { // sorted by record number
    if (!isClosed(e.geometry)) continue;
    const pts = toLocal(e.geometry);
    if (!nearArea(bboxOf(pts), 0)) continue;
    outlinesInArea++;
    fillPoly(pts, i => { hasSurvey[i] = 1; });
    const fit = fitRect(pts);
    if (!fit) { dropped.no_area++; continue; }
    if (!(fit.cx >= wx0 && fit.cx < wx1 && fit.cz >= wz0 && fit.cz < wz1)) { dropped.outside_region++; continue; }
    const kind = kindOfUse(e.use_code, e.levels, fit.area);
    let levels = e.levels;
    if (!(levels > 0) && e.height_cm > 0) { levels = Math.round(e.height_cm / 100 / RULES.metres_per_level); levelsFromHeight++; }
    if (!(levels > 0)) { levels = DEFAULT_LEVELS[kind]; levelsDefault++; }
    levels = Math.min(RULES.levels_max, Math.max(1, levels));
    cands.push({ id: e.rec, tag: e.use_code, kind, levels, basement: Math.min(RULES.basement_max, Math.max(0, e.basement)), use: useNumber(e.use_code), fit });
  }
  cands.sort((a, b) => b.fit.area - a.fit.area || a.id - b.id);
  const buildings = [];
  const MINB = RULES.building_min, MAXB = RULES.building_max;
  for (const c of cands) {
    const f = c.fit;
    const rec = { id: c.id, tag: c.tag, kind: c.kind, levels: c.levels, mode: f.mode, area_m2: Math.round(f.area), fit: [+f.cx.toFixed(2), +f.cz.toFixed(2), +f.w.toFixed(2), +f.d.toFixed(2)].map((v, k) => k === 0 ? +(v + AX).toFixed(2) : k === 1 ? +(v + AZ).toFixed(2) : v) };
    let w = Math.round(f.w), d = Math.round(f.d);
    if (w < MINB || d < MINB) { rec.status = 'dropped_small'; dropped.small++; bLog.push(rec); continue; }
    w = Math.min(w, MAXB); d = Math.min(d, MAXB);
    let x0 = Math.round(f.cx - w / 2), z0 = Math.round(f.cz - d / 2), x1 = x0 + w, z1 = z0 + d;
    const INS = RULES.region_inset, fullArea = w * d;
    x0 = Math.max(x0, wx0 + INS); z0 = Math.max(z0, wz0 + INS); x1 = Math.min(x1, wx1 - INS); z1 = Math.min(z1, wz1 - INS);
    let ok = x1 - x0 >= MINB && z1 - z0 >= MINB;
    while (ok) {
      let fx = -1, fz = -1;
      scan: for (let z = z0; z < z1; z++) for (let x = x0; x < x1; x++) if (bforb[x + z * W]) { fx = x; fz = z; break scan; }
      if (fx < 0) break;
      // cut one side so the forbidden tile falls outside; keep the largest remaining rectangle
      const opts = [[x0, fz + 1, x1, z1], [x0, z0, fx, z1], [x0, z0, x1, fz], [fx + 1, z0, x1, z1]];
      let best = null, bestA = -1;
      for (const o of opts) {
        const ow = o[2] - o[0], od = o[3] - o[1];
        if (ow < MINB || od < MINB) continue;
        if (ow * od > bestA) { bestA = ow * od; best = o; }
      }
      if (!best) { ok = false; break; }
      [x0, z0, x1, z1] = best;
    }
    if (!ok) { rec.status = 'dropped_conflict'; dropped.conflict++; bLog.push(rec); continue; }
    if ((x1 - x0) * (z1 - z0) < fullArea) shrunk++;
    for (let z = z0; z < z1; z++) for (let x = x0; x < x1; x++) {
      const i = x + z * W;
      if (surf[i] >= SURF.ALLEY && surf[i] <= SURF.STEPS) surf[i] = SURF.GROUND;
    }
    for (let z = Math.max(0, z0 - 1); z < Math.min(H, z1 + 1); z++) for (let x = Math.max(0, x0 - 1); x < Math.min(W, x1 + 1); x++) { bforb[x + z * W] = 1; bnear[x + z * W] = 1; }
    rec.status = 'kept'; rec.rect = [x0 + AX, z0 + AZ, x1 - x0, z1 - z0];
    bLog.push(rec);
    buildings.push({ id: c.id, x: x0, z: z0, w: x1 - x0, d: z1 - z0, kind: c.kind, levels: c.levels, basement: c.basement, use: c.use, sides: 0 });
  }

  // ---- street-facing sides ----
  const isRoad14 = i => surf[i] >= 1 && surf[i] <= 4;
  function anyIn(x0, z0, x1, z1, pred) { // half-open local rect, clipped to the area
    x0 = Math.max(0, x0); z0 = Math.max(0, z0); x1 = Math.min(W, x1); z1 = Math.min(H, z1);
    for (let z = z0; z < z1; z++) for (let x = x0; x < x1; x++) if (pred(x + z * W)) return true;
    return false;
  }
  function sidesMask(x, z, w, d) {
    const R = RULES.street_reach;
    let mask = 0;
    if (anyIn(x, z - R, x + w, z, isRoad14)) mask |= 1;          // -Z
    if (anyIn(x + w, z, x + w + R, z + d, isRoad14)) mask |= 2;  // +X
    if (anyIn(x, z + d, x + w, z + d + R, isRoad14)) mask |= 4;  // +Z
    if (anyIn(x - R, z, x, z + d, isRoad14)) mask |= 8;          // -X
    if (mask) return mask;
    // nearest road tile: expanding rings, best by (distance^2, z, x)
    const maxR = Math.max(W, H);
    let best = null;
    for (let r = 1; r <= maxR; r++) {
      if (best && best.d2 <= (r - 1) * (r - 1)) break;
      const xa = x - r, xb = x + w - 1 + r, za = z - r, zb = z + d - 1 + r;
      const visit = (tx, tz) => {
        if (tx < 0 || tz < 0 || tx >= W || tz >= H || !isRoad14(tx + tz * W)) return;
        const ox = tx < x ? x - tx : tx >= x + w ? tx - (x + w - 1) : 0, oz = tz < z ? z - tz : tz >= z + d ? tz - (z + d - 1) : 0;
        const d2 = ox * ox + oz * oz;
        if (!best || d2 < best.d2 || (d2 === best.d2 && (tz < best.tz || (tz === best.tz && tx < best.tx)))) best = { d2, tx, tz, ox, oz };
      };
      for (let tx = xa; tx <= xb; tx++) { visit(tx, za); visit(tx, zb); }
      for (let tz = za + 1; tz < zb; tz++) { visit(xa, tz); visit(xb, tz); }
    }
    if (!best) return 4;
    if (best.oz >= best.ox) return best.tz < z ? 1 : 4;
    return best.tx < x ? 8 : 2;
  }
  for (const b of buildings) b.sides = sidesMask(b.x, b.z, b.w, b.d);

  // ---- lots ----
  const road13near = new Uint8Array(N);
  for (let z = 0; z < H; z++) for (let x = 0; x < W; x++) {
    const s = surf[x + z * W];
    if (s < 1 || s > 3) continue;
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
      const tx = x + dx, tz = z + dz;
      if (tx >= 0 && tz >= 0 && tx < W && tz < H) road13near[tx + tz * W] = 1;
    }
  }
  // Blocks: land tiles joined without crossing a street or alley (class 1-3). A block that holds any
  // V-World outline is surveyed: what stands there is known, so no lot is made up in it. Lots remain the
  // stand-in for blocks the survey says nothing about.
  const surveyed = new Uint8Array(N);
  let blocks = 0, surveyedBlocks = 0;
  {
    const open = i => !(surf[i] >= SURF.MAJOR && surf[i] <= SURF.ALLEY) && water[i] === WATER.LAND;
    const label = new Int32Array(N).fill(-1), stack = new Int32Array(N), members = [];
    for (let s0 = 0; s0 < N; s0++) {
      if (label[s0] >= 0 || !open(s0)) continue;
      let sp = 0, has = false; stack[sp++] = s0; label[s0] = blocks; members.length = 0;
      while (sp) {
        const i = stack[--sp], x = i % W, z = (i - x) / W;
        members.push(i);
        if (hasSurvey[i]) has = true;
        if (x > 0 && label[i - 1] < 0 && open(i - 1)) { label[i - 1] = blocks; stack[sp++] = i - 1; }
        if (x < W - 1 && label[i + 1] < 0 && open(i + 1)) { label[i + 1] = blocks; stack[sp++] = i + 1; }
        if (z > 0 && label[i - W] < 0 && open(i - W)) { label[i - W] = blocks; stack[sp++] = i - W; }
        if (z < H - 1 && label[i + W] < 0 && open(i + W)) { label[i + W] = blocks; stack[sp++] = i + W; }
      }
      if (has) { surveyedBlocks++; for (const i of members) surveyed[i] = 1; }
      blocks++;
    }
  }
  const free = new Uint8Array(N);
  for (let z = wz0; z < wz1; z++) for (let x = wx0; x < wx1; x++) {
    const i = x + z * W, lx = x % CELL, lz = z % CELL;
    if (lx < 1 || lx >= CELL - 1 || lz < 1 || lz >= CELL - 1) continue;
    if (surveyed[i]) continue;
    if (surf[i] !== SURF.GROUND || water[i] !== WATER.LAND || (veg[i] & 1) || bnear[i] || road13near[i] || isSteep(x, z)) continue;
    free[i] = 1;
  }
  const lots = [];
  const isMajor = i => surf[i] === SURF.MAJOR, isWideMinor = i => surf[i] === SURF.MINOR && wideMinor[i] === 1;
  for (let cz = m; cz < ncz - m; cz++) for (let cx = m; cx < ncx - m; cx++) {
    const gcx = cx0 + cx, gcz = cz0 + cz;
    const order = LOT_ORDERS[hash2(gcx, gcz, 0x10705) % LOT_ORDERS.length];
    const bx = cx * CELL, bz = cz * CELL;
    for (let z = bz + 1; z < bz + CELL - 1; z++) for (let x = bx + 1; x < bx + CELL - 1; x++) {
      if (!free[x + z * W]) continue;
      for (const [lw, ld] of order) {
        if (x + lw > bx + CELL - 1 || z + ld > bz + CELL - 1) continue;
        let fits = true;
        chk: for (let zz = z; zz < z + ld; zz++) for (let xx = x; xx < x + lw; xx++) if (!free[xx + zz * W]) { fits = false; break chk; }
        if (!fits) continue;
        for (let zz = z - 1; zz <= z + ld; zz++) for (let xx = x - 1; xx <= x + lw; xx++) free[xx + zz * W] = 0;
        const gx = x + AX, gz = z + AZ;
        const A = RULES.commercial_major_reach, B = RULES.commercial_minor_reach;
        let zone;
        if (anyIn(x - A, z - A, x + lw + A, z + ld + A, isMajor) || anyIn(x - B, z - B, x + lw + B, z + ld + B, isWideMinor)) zone = 2;
        else zone = hash2(gx, gz, 0x20e5) % 4 === 0 ? 1 : 0;
        lots.push({ x, z, w: lw, d: ld, zone, sides: sidesMask(x, z, lw, ld), cx: gcx, cz: gcz });
        break;
      }
    }
  }

  // ---- spawns ----
  const spawns = [];
  {
    const E = RULES.spawn_edge, ccx = (wx0 + wx1) / 2, ccz = (wz0 + wz1) / 2;
    const list = [];
    for (let z = wz0 + E; z < wz1 - E; z++) for (let x = wx0 + E; x < wx1 - E; x++) {
      const i = x + z * W;
      if ((surf[i] !== SURF.MINOR && surf[i] !== SURF.ALLEY) || water[i] !== WATER.LAND) continue;
      const dx = x + 0.5 - ccx, dz = z + 0.5 - ccz;
      list.push([dx * dx + dz * dz, z, x]);
    }
    list.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2]);
    const S2 = RULES.spawn_spacing * RULES.spawn_spacing;
    for (const [, z, x] of list) {
      if (spawns.length >= RULES.spawn_max) break;
      if (spawns.some(s => (s[0] - x) * (s[0] - x) + (s[1] - z) * (s[1] - z) < S2)) continue;
      spawns.push([x, z]);
    }
  }

  // ---- final tile bytes ----
  const tiles = new Uint8Array(N);
  for (let i = 0; i < N; i++) tiles[i] = surf[i] | (water[i] << 3) | ((veg[i] & 1) << 5) | ((veg[i] & 2) << 5);

  buildings.sort((a, b) => a.z - b.z || a.x - b.x);
  lots.sort((a, b) => a.cz - b.cz || a.cx - b.cx || a.z - b.z || a.x - b.x);

  const g2 = v => +v.toFixed(2);
  return {
    region, cellOrigin: [cx0, cz0], cellCount: [ncx, ncz], origin: [AX, AZ], size: [W, H],
    lattice: { step: L, size: [LW, LH], data: hgt },
    tiles,
    buildings: buildings.map(b => ({ ...b, x: b.x + AX, z: b.z + AZ })),
    lots: lots.map(l => ({ ...l, x: l.x + AX, z: l.z + AZ })),
    spawns: spawns.map(s => [s[0] + AX, s[1] + AZ]),
    warnings,
    intermediate: {
      roads: roads.map(r => ({ id: r.id, highway: r.highway, class: r.cls, width: r.width, points: r.pts.map(p => [g2(p[0] + AX), g2(p[1] + AZ)]) })),
      buildings: bLog.slice().sort((a, b) => a.id - b.id),
      water: { ...waterInfo, skipped_relations_roads_file: skippedRelations },
      building_stats: { outlines_in_area: outlinesInArea, candidates: cands.length, kept: buildings.length, kept_shrunk: shrunk, dropped, levels_from_height: levelsFromHeight, levels_from_default: levelsDefault, blocks, surveyed_blocks: surveyedBlocks },
    },
  };
}
