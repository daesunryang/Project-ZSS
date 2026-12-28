// Makes the sounds of the campfire and of the explosion (docs/11 §2.23, §2.24) out of
// noise: no recording and no outside service, the same files every time.
//   node tools/audio/campfire_sounds.mjs [out_dir]     (needs ffmpeg with libvorbis)
import { spawnSync } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const RATE = 44100;
const out = process.argv[2] ?? 'assets/audio';
let seed = 20261227;
const rand = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const noise = () => rand() * 2 - 1;
const between = (low, high) => low + (high - low) * rand();
const seconds = (s) => Math.round(s * RATE);

// A two-pole filter (RBJ cookbook), as a function of one sample.
function filter(kind, hz, q = 0.707) {
  const w = (2 * Math.PI * hz) / RATE, c = Math.cos(w), a = Math.sin(w) / (2 * q);
  const b = { low: [(1 - c) / 2, 1 - c, (1 - c) / 2], high: [(1 + c) / 2, -1 - c, (1 + c) / 2], band: [a, 0, -a] }[kind];
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  return (x) => {
    const y = (b[0] * x + b[1] * x1 + b[2] * x2 + 2 * c * y1 - (1 - a) * y2) / (1 + a);
    x2 = x1; x1 = x; y2 = y1; y1 = y;
    return y;
  };
}

// Slow random movement around 1, `depth` = how far.
function breath(length, hz, depth) {
  const smooth = filter('low', hz), wave = Float64Array.from({ length }, () => smooth(noise()));
  const top = wave.reduce((m, v) => Math.max(m, Math.abs(v)), 1e-9);
  return wave.map((v) => 1 + (depth * v) / top);
}

// Adds a short burst of coloured noise; events run over the end into the start (a loop).
function pop(track, at, gain, hz, decaySec, q) {
  const colour = filter('band', hz, q), length = seconds(decaySec * 7);
  for (let i = 0; i < length; i++) track[(at + i) % track.length] += gain * colour(noise()) * Math.exp(-i / (decaySec * RATE));
}

function crackle(track, at, loud) {
  pop(track, at, 2.6 * loud, between(1300, 5200), between(0.0012, 0.005), between(1.2, 3.5));
  if (loud > 0.28) pop(track, at, 2.2 * loud, between(260, 620), between(0.008, 0.018), 1.4);
}

// Many small ones, few loud ones.
const loudness = (small, most) => Math.min(most, small * Math.pow(1 - rand(), -0.75));

// The end is blended into what comes before the start, so the loop has no seam.
function loop(length, sample) {
  const blend = seconds(0.5), long = Float64Array.from({ length: length + blend }, (_, i) => sample(i));
  const track = long.slice(blend);
  for (let i = 0; i < blend; i++) {
    const t = i / blend;
    track[length - blend + i] = track[length - blend + i] * Math.sqrt(1 - t) + long[i] * Math.sqrt(t);
  }
  return track;
}

function fire() {
  const length = seconds(16), slow = breath(length + RATE, 1.6, 0.75), gust = breath(length + RATE, 5, 0.4);
  const rumble = [filter('low', 170), filter('high', 45)], roar = [filter('band', 620, 0.5), filter('low', 2600)], hiss = [filter('high', 1400), filter('low', 7500)];
  const track = loop(length, (i) => {
    const move = slow[i] * gust[i];
    return 0.55 * move * rumble[1](rumble[0](noise())) + 0.15 * move * roar[1](roar[0](noise())) + 0.022 * move * move * hiss[1](hiss[0](noise()));
  });
  for (let i = 0; i < 16 * 8; i++) crackle(track, Math.floor(rand() * length), loudness(0.06, 0.8));
  for (let i = 0; i < 9; i++) {
    const at = Math.floor(rand() * length);
    for (let k = Math.floor(between(4, 11)); k > 0; k--) crackle(track, at + seconds(between(0, 0.16)), loudness(0.10, 0.6));
  }
  return track;
}

function sizzle() {
  const length = seconds(9), slow = breath(length + RATE, 2.2, 0.35), fast = breath(length + RATE, 38, 0.75);
  const top = filter('high', 3300), soft = filter('low', 9500);
  const track = loop(length, (i) => 0.20 * slow[i] * fast[i] * soft(top(noise())));
  for (let i = 0; i < 9 * 45; i++) pop(track, Math.floor(rand() * length), loudness(0.05, 0.5), between(2600, 7500), between(0.0008, 0.003), 1.6);
  for (let i = 0; i < 9 * 3; i++) pop(track, Math.floor(rand() * length), between(0.2, 0.7), between(700, 1500), between(0.004, 0.009), 2);
  return track;
}

// A piece of wood lands on the others: knocks, then sparks and a breath of flame.
function wood() {
  const track = new Float64Array(seconds(1.7));
  for (const [at, gain] of [[0.005, 1], [0.12, 0.55], [0.205, 0.28]]) {
    const start = seconds(at), pitch = between(0.92, 1.1);
    for (const [hz, decay, part] of [[178, 0.055, 0.6], [395, 0.04, 0.5], [742, 0.026, 0.32], [1180, 0.015, 0.2]])
      for (let i = 0; i < seconds(0.4); i++) track[start + i] += gain * part * Math.sin((2 * Math.PI * hz * pitch * i) / RATE) * Math.exp(-i / (decay * RATE));
    pop(track, start, gain * 1.6, 1900, 0.004, 0.8);
  }
  const flame = [filter('band', 420, 0.6), filter('low', 1500)];
  for (let i = 0; i < track.length; i++) {
    const t = i / RATE;
    track[i] += 0.9 * flame[1](flame[0](noise())) * Math.sin(Math.PI * Math.min(1, Math.max(0, (t - 0.1) / 1.5))) ** 2;
  }
  for (let i = 0; i < 26; i++) crackle(track, seconds(0.12 + 1.0 * rand() ** 1.7), loudness(0.05, 0.4));
  const end = seconds(0.25);
  for (let i = 0; i < end; i++) track[track.length - 1 - i] *= i / end;
  return track;
}

// A crack, the blow behind it, a rumble that rolls away, and what comes down again.
function blast() {
  const track = new Float64Array(seconds(3.6)), roll = breath(track.length, 7, 0.5);
  const crack = filter('high', 900), blow = [filter('low', 240), filter('low', 240)], rumble = [filter('low', 95), filter('high', 28)], air = [filter('low', 900), filter('high', 160)];
  let phase = 0;
  for (let i = 0; i < track.length; i++) {
    const t = i / RATE, rise = Math.min(1, t / 0.002);
    phase += (2 * Math.PI * (34 + 70 * Math.exp(-t * 11))) / RATE;
    const sum = 1.5 * crack(noise()) * Math.exp(-t / 0.028)
      + 7 * blow[1](blow[0](noise())) * Math.exp(-t / 0.17)
      + 1.5 * Math.sin(phase) * Math.exp(-t / 0.26)
      + 6 * roll[i] * rumble[1](rumble[0](noise())) * Math.exp(-t / 0.85)
      + 0.8 * roll[i] * air[1](air[0](noise())) * Math.exp(-t / 0.55);
    track[i] = Math.tanh(1.6 * rise * sum);
  }
  for (let i = 0; i < 46; i++) pop(track, seconds(0.35 + 1.9 * rand() ** 1.4), between(0.05, 0.22), between(500, 3200), between(0.004, 0.014), 1.2);
  const end = seconds(0.6);
  for (let i = 0; i < end; i++) track[track.length - 1 - i] *= i / end;
  return track;
}

function save(name, track, peakDb) {
  const top = track.reduce((m, v) => Math.max(m, Math.abs(v)), 0), gain = Math.pow(10, peakDb / 20) / top;
  const wav = Buffer.alloc(44 + track.length * 2);
  wav.write('RIFF', 0); wav.writeUInt32LE(36 + track.length * 2, 4); wav.write('WAVEfmt ', 8);
  wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(1, 22); wav.writeUInt32LE(RATE, 24);
  wav.writeUInt32LE(RATE * 2, 28); wav.writeUInt16LE(2, 32); wav.writeUInt16LE(16, 34);
  wav.write('data', 36); wav.writeUInt32LE(track.length * 2, 40);
  track.forEach((v, i) => wav.writeInt16LE(Math.round(v * gain * 32767), 44 + i * 2));
  const from = join(out, name + '.tmp.wav'), to = join(out, name + '.ogg');
  writeFileSync(from, wav);
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', '-i', from, '-c:a', 'libvorbis', '-q:a', '4', '-bitexact', to], { encoding: 'utf8' });
  rmSync(from);
  if (run.status !== 0) throw new Error(`ffmpeg: ${run.error ?? run.stderr}`);
  console.log(name, (track.length / RATE).toFixed(2) + ' s');
}

for (const folder of ['campfire', 'explosion']) mkdirSync(join(out, folder), { recursive: true });
save('campfire/fire', fire(), -2);
save('campfire/sizzle', sizzle(), -3);
save('campfire/wood', wood(), -2);
save('explosion/blast', blast(), -4);
