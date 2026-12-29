// The B shots of the long guns (user, 2026-12-29), mixed from recordings of real guns: crack, body,
// thump, action, tail. Used by gun_sounds.mjs. The 9mm guns and the revolver are not made here.
import { load, biquad, RATE, peak, rms, onsets, shape, BANDS } from './long_gun_dsp.mjs';
let LIB = '';
export const useLibrary = (folder) => { LIB = folder.replace(/[\\/]?$/, '/'); };
const sec = (s) => Math.round(s * RATE);
const cache = new Map();
const near = (rec, ch) => { const k = rec + ch; if (!cache.has(k)) { const x = load(LIB + rec + '.wav', ch); cache.set(k, [x, onsets(x)]); } return cache.get(k); };
// `n` samples from just before shot `i` of a recording, peak 1, played `pitch` times as fast.
function cut(rec, ch, i, n, pitch = 1, lead = 0.0015) {
  const [x, at] = near(rec, ch), from = at[i % at.length] - sec(lead), y = new Float64Array(n);
  for (let k = 0; k < n; k++) { const p = from + k * pitch, a = Math.floor(p), f = p - a; y[k] = (x[a] ?? 0) * (1 - f) + (x[a + 1] ?? 0) * f; }
  const m = peak(y.subarray(0, sec(0.1))); return y.map((v) => v / m);
}
const env = (x, hold, tau, rise = 0) => x.map((v, i) => { const t = i / RATE; return v * (t < rise ? t / rise : 1) * (t < hold ? 1 : Math.exp(-(t - hold) / tau)); });
const drive = (x, d) => { const k = Math.tanh(d); return x.map((v) => Math.tanh(v * d) / k); };
const eq = (x, list) => list.reduce((y, [type, hz, q, db]) => biquad(y, type, hz, q, db), x);
const add = (to, x, gain, at = 0) => { const o = sec(at); for (let i = 0; i < x.length && i + o < to.length; i++) to[i + o] += x[i] * gain; };
const g = (db) => 10 ** (db / 20);

// Evens out what is under the attack: each 1 ms block is raised towards the envelope wanted, never the attack itself.
function raise(x, most) { // upward: quiet parts of the body come up by at most `most` dB
  const y = new Float64Array(x.length); let e = 1; const fall = Math.exp(-1 / (0.012 * RATE));
  for (let i = 0; i < x.length; i++) { e = Math.max(Math.abs(x[i]), e * fall, 1e-4); y[i] = x[i] * Math.min(e ** -0.62, g(most)); }
  return y;
}

// r: recording near, c: its channel, p: pitch; crack [hp Hz, tau s, dB]; body [hold, tau, raise dB, drive, dB, eq];
// thump [from Hz, to Hz, tau, dB]; action [rec, from s, sec, hp Hz, at s, dB, pitch]; tail [rec, ch, rise, tau, lp Hz, dB]; echo [[s, dB, lp Hz]]
export const GUNS = {
  smg_45: { crest: 13, tone: [-8,-2.5,-5,-13,-22], name: '.45 기관단총', r: ['Carl Gustav M45/G_31P', 0], p: 0.82, len: 0.9, crack: [1700, 0.012, -2], body: [0.018, 0.045, 18, 2.6, 0, [['hp', 90, 0.7], ['pk', 620, 0.9, 6], ['hs', 5000, 0.7, -5]]],
    thump: [150, 72, 0.055], action: [['Model 12/K_22P', 4.795, 0.1], 900, 0.055, -8, 0.9], tail: ['Carl Gustav M45/G_20P', 1, 0.02, 0.13, 3800, -12], echo: [], rate: 0.092, shots: 5 },
  rifle_556: { crest: 14.5, tone: [-7,-10,-11,-2,-7], name: '5.56 소총', r: ['AR-15/D_32P', 1], p: 1.12, len: 1.3, crack: [3400, 0.016, 5], body: [0.010, 0.038, 20, 2.8, -1, [['hp', 190, 0.7], ['pk', 3300, 0.8, 9], ['pk', 700, 0.8, -5]]],
    thump: [185, 88, 0.040], action: [['Model 12/K_22P', 4.795, 0.1], 2400, 0.050, -13, 1.6], tail: ['AR-15/D_24P', 1, 0.03, 0.20, 9000, -11], echo: [[0.115, -15, 5000]], rate: 0.08, shots: 5 },
  rifle_762x39: { crest: 12.5, tone: [-5,-4,-6.5,-7,-15], name: '7.62×39 소총', r: ['AK-47/C_28P', 1], p: 0.88, len: 1.5, crack: [1900, 0.014, 0], body: [0.022, 0.062, 20, 3.4, 1, [['hp', 70, 0.7], ['pk', 330, 0.9, 7], ['pk', 1250, 1.2, 4], ['hs', 6000, 0.7, -4]]],
    thump: [140, 58, 0.075], action: [['Model 12/K_22P', 4.795, 0.11], 1100, 0.060, -7, 1.05], tail: ['AK-47/C_31P', 1, 0.03, 0.24, 4200, -10], echo: [[0.16, -14, 2200]], rate: 0.1, shots: 4 },
  rifle_hunting: { crest: 12.5, tone: [-4.5,-7,-4,-7,-11], name: '.308 사냥 소총', r: ['1917/B_24P', 0], p: 0.94, len: 2.1, crack: [2300, 0.018, 3], body: [0.020, 0.080, 18, 2.6, 1, [['hp', 55, 0.7], ['pk', 900, 0.8, 4], ['pk', 220, 0.9, 3]]],
    thump: [120, 48, 0.110], tail: ['1917/B_16P', 1, 0.04, 0.42, 6000, -7], echo: [[0.19, -11, 3200], [0.41, -16, 1800]], shots: 1 },
  rifle_sniper: { crest: 11.5, tone: [-2,-7,-10,-8,-12], name: '.308 저격 소총', r: ['Tikka/W_29P', 0], p: 0.78, len: 3.0, crack: [2900, 0.026, 6], body: [0.030, 0.110, 20, 3.6, 2, [['hp', 38, 0.7], ['ls', 160, 0.7, 7], ['pk', 480, 0.9, 3], ['pk', 1500, 1, -4]]],
    thump: [98, 34, 0.190], tail: ['Tikka/W_24P', 1, 0.05, 0.75, 3600, -5], echo: [[0.24, -8, 2600], [0.52, -12, 1500], [0.95, -17, 900]], shots: 1 },
  rifle_lever: { crest: 14, tone: [-10,-5,-2.5,-12,-22], name: '레버액션 소총', r: ['Marlin 336/I_22P', 1], p: 1.0, len: 1.6, crack: [1500, 0.010, -3], body: [0.016, 0.055, 16, 2.0, 1, [['hp', 110, 0.7], ['pk', 780, 1.1, 8], ['hs', 3500, 0.7, -7]]],
    thump: [165, 78, 0.060], tail: ['Marlin 336/I_17P', 0, 0.04, 0.34, 2600, -8], echo: [[0.27, -12, 1700]], shots: 1 },
  shotgun_pump: { crest: 11.5, tone: [-4,-4,-13,-5.5,-9], name: '펌프 산탄총', r: ['Nova/O_21P', 0], p: 0.80, len: 1.7, crack: [1300, 0.020, -2], body: [0.050, 0.075, 22, 4.2, 2, [['hp', 45, 0.7], ['ls', 200, 0.7, 8], ['pk', 2600, 0.8, 4], ['pk', 850, 1, -5]]],
    thump: [105, 42, 0.150], tail: ['Nova/O_17P', 0, 0.03, 0.28, 2400, -9], echo: [[0.14, -14, 1500]], shots: 1 },
  shotgun_double: { crest: 10.5, tone: [-2,-5,-8,-14,-23], name: '쌍열 산탄총', r: ['CD/H_21P', 1], p: 0.70, len: 2.2, crack: [900, 0.030, -1], body: [0.065, 0.120, 24, 5.5, 3, [['hp', 36, 0.7], ['ls', 130, 0.7, 9], ['pk', 380, 0.9, 5], ['hs', 3200, 0.7, -6]]],
    thump: [84, 32, 0.230], tail: ['CD/H_16P', 1, 0.05, 0.55, 1900, -6], echo: [[0.21, -11, 1300], [0.46, -16, 900]], shots: 1 },
};

// how: { thump dB more, tail dB more, long: times as long, drive }
export function shot(gun, take, how = {}) {
  const n = sec(gun.len * (how.long ?? 1)), out = new Float64Array(n), p = gun.p * (1 + 0.015 * ((take % 3) - 1));
  const raw = cut(gun.r[0], gun.r[1], take, n, p);
  add(out, env(biquad(raw, 'hp', gun.crack[0]), 0.002, gun.crack[1]), g(gun.crack[2]));
  const [hold, tau, up, d, db, list] = gun.body;
  let body = eq(env(raise(raw, up), hold, tau), list); const m = peak(body); body = drive(body.map((v) => v / m), d * (how.drive ?? 1));
  add(out, body, g(db));
  const [a, b, t] = gun.thump, tt = t * (how.long ?? 1), th = new Float64Array(n); let ph = 0;
  for (let i = 0; i < n; i++) { const s = i / RATE, hz = b + (a - b) * Math.exp(-s / (t * 0.45)); ph += 2 * Math.PI * hz / RATE; th[i] = Math.sin(ph) * Math.min(s / 0.0015, 1) * Math.exp(-s / tt); }
  // Half of the thump is a note, half is rumble: a note alone is a drum.
  let seed = 12345 + take; const rough = steep(new Float64Array(n).map(() => (seed = (seed * 48271) % 2147483647) / 1073741823.5 - 1), 0, a * 1.1), rq = peak(rough);
  for (let i = 0; i < n; i++) { const s = i / RATE; th[i] = th[i] * 0.6 + rough[i] / rq * 0.9 * Math.min(s / 0.002, 1) * Math.exp(-s / (tt * 1.1)); }
  const low = drive(th, 1.8);
  if (gun.action) { const [[rec, from, len], hp, at, adb, ap] = gun.action, x = load(LIB + rec + '.wav', 0, from, len), y = new Float64Array(Math.floor(x.length / ap)).map((_, i) => x[Math.floor(i * ap)] ?? 0), f = biquad(y, 'hp', hp), q = peak(f); add(out, env(f.map((v) => v / q), 0.01, 0.03), g(adb), at); }
  const [trec, tch, rise, ttau, tlp, tldb] = gun.tail, long = ttau * (how.long ?? 1), tl = biquad(biquad(env(raise(cut(trec, tch, take, n, 1), 26), 0.05, long, rise), 'lp', tlp), 'hp', 90), tm = peak(tl);
  add(out, tl.map((v) => v / tm), g(tldb + (how.tail ?? 0)));
  // What comes back from far away is a wash, not a second knock.
  for (const [at, edb, lp] of gun.echo) { const e = biquad(biquad(env(raise(raw, 26), 0.05, 0.10 + at * 0.25, 0.045), 'lp', lp), 'lp', lp), q = peak(e); add(out, e.map((v) => v / q), g(edb - 2 + (how.tail ?? 0)), at); }
  for (let i = 0; i < 22; i++) out[i] *= i / 22;
  return toned(out, low, gun, how);
}
const steep = (x, a, b) => { let y = x; if (a) y = biquad(biquad(y, 'hp', a, 0.54), 'hp', a, 1.31); return b ? biquad(biquad(y, 'lp', b, 0.54), 'lp', b, 1.31) : y; };
// Turns five parts (the thump, and four bands of the recordings) up or down, and the final drive, until the finished
// shot has the tone and the punch (peak over body) wanted.
function toned(x, low, gun, how) {
  const part = [low, steep(x, 110, 500), steep(x, 500, 1500), steep(x, 1500, 5000), steep(x, 5000, 0)];
  const want = gun.tone.map((v, i) => v + (i === 0 ? how.thump ?? 0 : 0)), gain = [0, 0, 0, 0, 0]; let y = x, d = 1.9;
  for (let turn = 0; turn < 14; turn++) {
    const mix = x.map((_, k) => part.reduce((sum, b, i) => sum + b[k] * g(gain[i]), 0));
    y = master(mix, d); const got = shape(y);
    got.bands.forEach((v, i) => { gain[i] = Math.max(-30, Math.min(30, gain[i] + (want[i] - v) * 0.6)); });
    d = Math.max(1.2, Math.min(14, d * 10 ** ((got.crest - (gun.crest + (how.crest ?? 0))) / 40)));
  }
  return y;
}
// Loud and whole: soft clip into -1 dB, no pumping, the last quarter fades to nothing.
function master(x, d) {
  let y = biquad(x, 'hp', 30); const m = peak(y); y = drive(y.map((v) => v / m), d);
  const n = y.length, f = Math.round(n * 0.75), q = peak(y); return y.map((v, i) => v / q * 0.89 * (i < f ? 1 : Math.cos((i - f) / (n - f) * Math.PI / 2) ** 2));
}
