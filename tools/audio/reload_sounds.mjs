// Makes what the hands are heard doing on every gun that is no pistol or revolver (docs/11 §2.31)
// out of recordings from freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/reload_sounds.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
// Something done to the gun is three layers: the metal itself, the dull knock it gives the gun
// and whoever holds it, and what is left hanging in the air. Between those the hands move:
// cloth, a gun that is turned, a pouch, loose rounds.
import { spawnSync } from 'node:child_process';
import { join } from 'node:path';

const [recordings, out = 'assets/audio/firearm'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: reload_sounds.mjs <folder with <number>.mp3> [out_dir]');

const RATE = 44100, TOP = 0.7, BENT = 1.4;
// What is done: [seconds before the hit (GunSounds.LEAD_SEC and what is heard at once), seconds
// after it, dB of its loudest 50 ms, dB of the knock against the metal].
const DONE = {
  out: [0.02, 0.26, -21, -10], click: [0.02, 0.24, -21, -14], round: [0.10, 0.22, -20, -11], seat: [0.08, 0.26, -17, -5],
  back: [0.10, 0.16, -18, -9], forward: [0.15, 0.22, -16, -7], slam: [0.03, 0.25, -15, -6], shut: [0.08, 0.22, -18, -8],
};
// The assault rifles are heard doing it step by step, so a sound of theirs has more before and after its hit.
const STEPS = {
  ar_out: [0.08, 0.27, -21, -14], ar_seat: [0.19, 0.24, -17, -10], ar_slam: [0.05, 0.36, -15, -10],
  kr_out: [0.12, 0.24, -21, -13], kr_seat: [0.21, 0.22, -17, -9], kr_back: [0.14, 0.20, -18, -9], kr_slam: [0.05, 0.36, -15, -10],
  ak_back: [0.14, 0.16, -18, -9],
};
// kind of gun: { what is done: [freesound number, seconds of the hit in each take] }; a take of several steps
// is a list of [number, seconds of the hit, when that is heard, dB against the first one, seconds before, after].
const GUNS = {
  ar: {
    // The button and the way out; the well, then the catch; the catch let go, then the bolt home.
    out: [0, [[263513, 0.245], [263513, 0.025, -0.06, -7, 0.01, 0.05]], [[263513, 2.281], [427599, 0.80, -0.06, -7, 0.01, 0.06]]],
    seat: [0, [[263513, 1.58, 0, 0, 0.02], [263513, 1.068, -0.15, -6, 0.04, 0.10]], [[263513, 2.9, 0, 0, 0.03], [588734, 0.945, -0.14, -6, 0.05, 0.10]],
      [[588734, 1.36, 0, 0, 0.03], [588734, 0.592, -0.15, -7, 0.02, 0.12]]],
    slam: [0, [[142893, 3.75], [263513, 4.27, -0.02, -4, 0.02, 0.10]], [[142893, 15.28], [263513, 4.27, -0.02, -5, 0.02, 0.10]], [[427599, 4.285], [142893, 3.75, 0.02, -5, 0.02, 0.30]]],
  },
  kr: {
    // The paddle, then the magazine rocks out; hooked in front, rocked back, caught.
    out: [0, [[674742, 0.29, 0, 0, 0.10], [674742, 0.07, -0.10, -5, 0.01, 0.06]], [[725403, 0.90, 0, 0, 0.09], [674742, 0.11, -0.10, -5, 0.01, 0.05]]],
    seat: [0, [[674742, 1.115, 0, 0, 0.05], [674742, 0.865, -0.18, -5, 0.02, 0.07], [674742, 0.955, -0.09, -6, 0.03, 0.05]],
      [[725403, 2.53, 0, 0, 0.05], [725403, 2.155, -0.18, -5, 0.02, 0.07], [725403, 2.33, -0.09, -6, 0.03, 0.05]]],
    back: [0, [[142892, 9.98]], [[171632, 0.24, 0, 0, 0.08]]], slam: [0, [[142892, 6.42]], [[142892, 8.8]], [[171631, 0.10]]],
  },
  rifle: { out: [263513, 0.245, 2.281], seat: [263513, 1.58, 2.9], back: [263513, 3.53], slam: [263513, 3.668, 4.276] },
  ak: { back: [142892, 9.98], slam: [142892, 6.42, 8.8] },
  smg: { out: [628693, 0.035], seat: [628693, 1.1], back: [628693, 1.838], slam: [628693, 2.177], forward: [628693, 2.177] },
  bolt: { click: [370345, 0.13, 7.67, 9.43], back: [370345, 0.485, 8.0, 9.84], forward: [370345, 0.87, 8.34, 10.16], shut: [370345, 1.21, 8.725, 10.47], round: [508747, 12.855, 15.69, 18.64] },
  lever: { back: [142895, 3.875, 6.845], forward: [142895, 4.165, 19.635] },
  pump: { round: [673317, 1.588, 4.41, 7.107], back: [755495, 0.195, 4.79], forward: [755495, 0.41, 4.985] },
  double: { click: [52202, 0.37], round: [673317, 9.675], seat: [52202, 5.39] },
};
// What the hands do between that: seconds, dB of its loudest 50 ms, and in each take the pieces
// [freesound number, from, to, where it goes, dB against the first one].
const HANDS = {
  down: [0.50, -26, [[555307, 1.90, 2.36, 0.00, 0], [719241, 3.92, 4.24, 0.10, -7], [701049, 10.68, 10.79, 0.17, -12]],
    [[555307, 12.95, 13.42, 0.00, 0], [460850, 13.22, 13.55, 0.08, -8], [701049, 14.02, 14.10, 0.20, -13]],
    [[555307, 5.80, 6.30, 0.00, 0], [719241, 0.62, 0.95, 0.08, -8], [701049, 14.72, 14.80, 0.18, -13]]],
  pouch: [0.55, -24, [[658410, 1.10, 1.62, 0.00, 0], [736382, 0.16, 0.58, 0.06, -3], [870997, 0.96, 1.20, 0.22, -11]],
    [[658410, 0.18, 0.72, 0.00, 0], [736382, 0.10, 0.52, 0.12, -4], [870997, 0.00, 0.20, 0.10, -12]],
    [[658410, 2.98, 3.52, 0.00, 0], [736382, 0.20, 0.58, 0.02, -3], [719241, 2.47, 2.75, 0.16, -10]]],
  shells: [0.50, -23, [[658410, 1.20, 1.60, 0.00, 0], [870997, 0.64, 0.84, 0.06, 0], [870997, 0.96, 1.14, 0.22, -3]],
    [[658410, 0.30, 0.70, 0.00, 0], [870997, 1.18, 1.54, 0.08, 0]],
    [[658410, 3.10, 3.50, 0.00, 0], [870997, 0.78, 1.02, 0.04, -1], [870997, 1.36, 1.52, 0.26, 0]]],
  up: [0.55, -25, [[719241, 8.44, 8.60, 0.00, -9], [555307, 9.66, 10.12, 0.02, 0], [701049, 27.64, 27.80, 0.33, -8]],
    [[460850, 14.34, 14.50, 0.00, -10], [555307, 14.30, 14.80, 0.02, 0], [701049, 26.75, 26.90, 0.35, -8]],
    [[719241, 2.27, 2.45, 0.00, -10], [555307, 13.10, 13.58, 0.03, 0], [701049, 23.38, 23.54, 0.34, -9]]],
};
// The knock: a full magazine that lands in a pouch, without what is bright of it.
const KNOCK = [736382, 0.38];

const ffmpeg = (args, input) => {
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', ...args], { input, maxBuffer: 1 << 28 });
  if (run.status !== 0) throw new Error(String(run.error ?? run.stderr));
  return run.stdout;
};
const heard = {};
function recording(id, filter = 'highpass=f=90,highpass=f=90') {
  const key = id + filter;
  if (!heard[key]) {
    const raw = ffmpeg(['-i', join(recordings, id + '.mp3'), '-af', `aformat=channel_layouts=mono,${filter}`, '-ar', String(RATE), '-f', 'f32le', '-']);
    heard[key] = new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length));
  }
  return heard[key];
}
/** The power of the loudest 50 ms, as an amplitude. */
function loudest(y) {
  const w = Math.round(0.05 * RATE);
  let most = 0, sum = 0;
  for (let i = 0; i < y.length; i++) { sum += y[i] ** 2 - (i >= w ? y[i - w] ** 2 : 0); most = Math.max(most, sum); }
  return Math.sqrt(most / w);
}
const db = (v) => 10 ** (v / 20);
function add(y, x, at, gain) { for (let i = 0; i < x.length && at + i < y.length; i++) if (at + i >= 0) y[at + i] += x[i] * gain; }
/** A little of the place around it: thinned echoes that die within a fifth of a second. */
let dice = 7;
const chance = () => (dice = (dice * 48271) % 2147483647) / 2147483647;
const PLACE = Array.from({ length: 90 }, (_, i) => { const t = 0.006 + 0.19 * (i / 90) ** 1.3; return [Math.round(t * RATE), (chance() < 0.5 ? -1 : 1) * 0.10 * Math.exp(-t / 0.055)]; });
function placed(y) {
  const wet = new Float32Array(y.length);
  for (const [late, share] of PLACE) add(wet, y, late, share);
  let dull = 0;
  return y.map((v, i) => v + (dull += 0.35 * (wet[i] - dull)));
}
/** That loud; a single sharp hit would stand out of it, its top is bent over, though not by more than BENT. */
function levelled(y, level) {
  const peak = y.reduce((most, v) => Math.max(most, Math.abs(v)), 0) / TOP, gain = Math.min(db(level) / loudest(y), BENT / peak);
  return { y: y.map((v) => TOP * Math.tanh(v * gain / TOP)), bent: 20 * Math.log10(peak * gain) };
}
function write(name, y) {
  ffmpeg(['-f', 'f32le', '-ar', String(RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', '-bitexact', join(out, name + '.ogg')], Buffer.from(y.buffer));
}

/** What is heard around the loudest moment near there. */
function piece(id, near, before, after) {
  const x = recording(id), span = Math.round(0.01 * RATE);
  let hit = Math.round(near * RATE);
  for (let i = hit - span, end = hit + span; i < end; i++) if (Math.abs(x[i]) > Math.abs(x[hit])) hit = i;
  const n = Math.round((before + after) * RATE), from = hit - Math.round(before * RATE), fade = 0.5 * after * RATE;
  return { hit, x: Float32Array.from({ length: n }, (_, i) => (x[from + i] ?? 0) * Math.min(1, i / (0.006 * RATE)) * Math.min(1, (n - i) / fade) ** 2) };
}
function cut([[id, near, , , early, late], ...steps], [before, after, level, knock], take) {
  const { hit, x } = piece(id, near, early ?? before, late ?? after), y = new Float32Array(Math.round((before + after) * RATE) + Math.round(0.16 * RATE));
  add(y, x, Math.round(before * RATE) - Math.round((early ?? before) * RATE), 1);
  for (const [other, there, at, gain, lead, tail] of steps) {
    const step = piece(other, there, lead, tail).x;
    add(y, step, Math.round((before + at - lead) * RATE), db(gain) * loudest(x) / loudest(step));
  }
  // No two knocks alike: played a little slower or faster.
  const low = recording(KNOCK[0], 'highpass=f=80,highpass=f=80,lowpass=f=420,lowpass=f=420'), speed = [1.12, 0.94, 1.03][take % 3];
  const thud = Float32Array.from({ length: Math.round(0.17 * RATE) }, (_, i) => {
    const at = (KNOCK[1] - 0.015) * RATE + i * speed, whole = Math.floor(at), end = 0.17 * RATE;
    return ((low[whole] ?? 0) + ((low[whole + 1] ?? 0) - (low[whole] ?? 0)) * (at - whole)) * Math.min(1, i / (0.004 * RATE)) * ((end - i) / end) ** 1.5;
  });
  add(y, thud, Math.round((before - 0.012) * RATE), db(knock) * loudest(y) / loudest(thud));
  return { hit: hit / RATE, ...levelled(placed(y), level) };
}

function moved(pieces, sec, level) {
  const y = new Float32Array(Math.round(sec * RATE));
  pieces.forEach(([id, from, to, at, gain], index) => {
    const x = recording(id, index === 0 && gain === 0 ? 'highpass=f=220,highpass=f=220' : 'highpass=f=90,highpass=f=90').slice(Math.round(from * RATE), Math.round(to * RATE));
    const edge = Math.min(0.09 * RATE, x.length / 3);
    add(y, x.map((v, i) => v * Math.min(1, i / edge) * Math.min(1, (x.length - i) / edge)), Math.round(at * RATE), db(gain) / loudest(x));
  });
  return levelled(placed(y.map((v, i) => v * Math.min(1, (y.length - i) / (0.08 * RATE)))), level);
}

for (const [gun, sounds] of Object.entries(GUNS)) for (const [done, [id, ...takes]] of Object.entries(sounds)) takes.forEach((take, i) => {
  const kind = `${gun}_${done}`, steps = id ? [[id, take]] : take, name = kind + (takes.length > 1 ? `_${i + 1}` : '');
  const { hit, y, bent } = cut(steps, STEPS[kind] ?? DONE[done], i);
  write(name, y);
  console.log(name.padEnd(17), steps.map((step) => step[0]).join(' '), hit.toFixed(3), `top ${bent.toFixed(1)} dB`);
});
for (const [done, [sec, level, ...takes]] of Object.entries(HANDS)) takes.forEach((pieces, i) => {
  const { y, bent } = moved(pieces, sec, level);
  write(`hands_${done}_${i + 1}`, y);
  console.log(`hands_${done}_${i + 1}`.padEnd(17), pieces.map((p) => p[0]).join(' '), `top ${bent.toFixed(1)} dB`);
});
