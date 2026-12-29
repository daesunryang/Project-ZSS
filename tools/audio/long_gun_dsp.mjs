// Small sound tools: 44100 Hz, mono Float64Array.
import { spawnSync } from 'node:child_process';
export const RATE = 44100;
export function load(file, channel = 0, from = 0, sec = 0) {
  const args = ['-v', 'error', ...(from > 0 ? ['-ss', String(from)] : []), ...(sec > 0 ? ['-t', String(sec)] : []), '-i', file, '-af', `pan=mono|c0=c${channel}`, '-ar', String(RATE), '-f', 'f32le', '-'];
  const run = spawnSync('ffmpeg', args, { maxBuffer: 1 << 28 });
  if (run.status !== 0) throw new Error(file + ': ' + run.stderr);
  const b = run.stdout; const f = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + (b.length & ~3)));
  return Float64Array.from(f);
}
// RBJ biquads
export function biquad(x, type, hz, q = 0.707, db = 0) {
  const w = 2 * Math.PI * hz / RATE, c = Math.cos(w), s = Math.sin(w), al = s / (2 * q), A = 10 ** (db / 40);
  let b0, b1, b2, a0, a1, a2;
  if (type === 'lp') { b0 = (1 - c) / 2; b1 = 1 - c; b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'hp') { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'bp') { b0 = al; b1 = 0; b2 = -al; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; }
  else if (type === 'pk') { b0 = 1 + al * A; b1 = -2 * c; b2 = 1 - al * A; a0 = 1 + al / A; a1 = -2 * c; a2 = 1 - al / A; }
  else if (type === 'ls' || type === 'hs') { const k = 2 * Math.sqrt(A) * al, g = type === 'ls' ? 1 : -1;
    b0 = A * ((A + 1) - g * (A - 1) * c + k); b1 = g * 2 * A * ((A - 1) - g * (A + 1) * c); b2 = A * ((A + 1) - g * (A - 1) * c - k);
    a0 = (A + 1) + g * (A - 1) * c + k; a1 = -g * 2 * ((A - 1) + g * (A + 1) * c); a2 = (A + 1) + g * (A - 1) * c - k; }
  const y = new Float64Array(x.length); let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) { const v = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0; x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v; }
  return y;
}
export const rms = (x, a = 0, b = x.length) => { let s = 0; b = Math.min(b, x.length); for (let i = a; i < b; i++) s += x[i] * x[i]; return Math.sqrt(s / Math.max(b - a, 1)); };
export const peak = (x) => x.reduce((m, v) => Math.max(m, Math.abs(v)), 0);
export const dB = (v) => 20 * Math.log10(Math.max(v, 1e-9));
// The shots of a recording: where it jumps, `gap` seconds apart.
export function onsets(x, gap = 0.6, share = 0.25) {
  const m = peak(x) * share, out = [];
  for (let i = 0; i < x.length; i++) if (Math.abs(x[i]) > m && (!out.length || i - out.at(-1) > gap * RATE)) out.push(i);
  return out;
}
// Shape of one shot: length over -20 dB, share of energy in five bands (first 0.25 s).
export const BANDS = [[30, 150], [150, 500], [500, 1500], [1500, 5000], [5000, 14000]];
export function shape(x) {
  const n = Math.round(0.25 * RATE), e = BANDS.map(([a, b]) => { let y = biquad(biquad(x, 'hp', a), 'lp', b); y = biquad(biquad(y, 'hp', a), 'lp', b); return rms(y, 0, n) ** 2; });
  const sum = e.reduce((p, v) => p + v, 0), w = Math.round(0.01 * RATE), env = [];
  for (let i = 0; i + w <= x.length; i += w) env.push(rms(x, i, i + w));
  const top = Math.max(...env), first = env.indexOf(top); let last = first; env.forEach((v, i) => { if (v > top * 0.1) last = i; });
  return { bands: e.map((v) => 10 * Math.log10(v / sum + 1e-9)), len20: (last - first + 1) * 10, crest: dB(peak(x) / rms(x, 0, n)), env };
}
export const line = (s) => `${s.bands.map((v) => v.toFixed(0).padStart(4)).join(' ')} | -20dB after ${String(s.len20).padStart(4)} ms | peak over body ${s.crest.toFixed(1)} dB`;
