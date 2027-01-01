// Makes the blows of zombies against doors, walls and fences, and those going to pieces (docs/11 §2.34),
// out of recordings from freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/wood_blows.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
import { spawnSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

const [recordings, out = 'assets/audio/structure'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: wood_blows.mjs <folder with <number>.mp3> [out_dir]');

const RATE = 44100, LEAD_SEC = 0.01;
// name: [seconds, dB of its loudest 50 ms, layers [freesound number, seconds of the hit, when it is heard, dB]].
// The fist on a door is dull; a knock of wood on wood gives it the edge that carries outside.
const SOUNDS = {
  blow_1: [0.55, -14, [[250539, 3.49, 0, 0], [651473, 0.04, 0, -11]]],
  blow_2: [0.55, -14, [[250539, 8.15, 0, 0], [651473, 0.20, 0, -9]]],
  blow_3: [0.55, -14, [[250539, 12.81, 0, 0], [577276, 3.90, 0, -5]]],
  blow_4: [0.60, -14, [[211450, 12.89, 0, 0], [250539, 10.48, 0, -2]]],
  break_1: [1.60, -12, [[723974, 0.09, 0, 0], [250539, 8.15, 0, -2], [873248, 0.68, 0.06, -9]]],
  break_2: [1.60, -12, [[723974, 0.09, 0, 0], [211450, 12.89, 0, -2], [873248, 3.19, 0.08, -8], [391961, 0.17, 0.12, -7]]],
};

const ffmpeg = (args, input) => {
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', ...args], { input, maxBuffer: 1 << 28 });
  if (run.status !== 0) throw new Error(String(run.error ?? run.stderr));
  return run.stdout;
};
const loaded = {};
const recording = (id) => loaded[id] ??= (() => {
  const raw = ffmpeg(['-i', join(recordings, id + '.mp3'), '-af', 'aformat=channel_layouts=mono,highpass=f=45', '-ar', String(RATE), '-f', 'f32le', '-']);
  return new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length));
})();
/** Root mean square of the loudest 50 ms. */
const loudest = (a) => {
  const n = Math.round(0.05 * RATE);
  let sum = 0, most = 0;
  for (let i = 0; i < a.length; i++) { sum += a[i] ** 2 - (i >= n ? a[i - n] ** 2 : 0); most = Math.max(most, sum); }
  return Math.sqrt(most / n);
};
const gain = (db) => 10 ** (db / 20);

mkdirSync(out, { recursive: true });
for (const [name, [seconds, db, layers]] of Object.entries(SOUNDS)) {
  const mix = new Float32Array(Math.round(seconds * RATE));
  for (const [id, hit, at, layerDb] of layers) {
    const from = Math.round((hit - LEAD_SEC) * RATE), to = Math.round(at * RATE);
    const piece = recording(id).slice(Math.max(from, 0), from + mix.length - to);
    const scale = gain(layerDb) / loudest(piece);
    for (let i = 0; i < piece.length; i++) mix[to + i] += piece[i] * scale * Math.min(i / (0.004 * RATE), 1);
  }
  const scale = gain(db) / loudest(mix), fade = 0.35 * mix.length;
  // tanh rounds off the few tops that would clip.
  for (let i = 0; i < mix.length; i++) mix[i] = 0.9 * Math.tanh(mix[i] * scale / 0.9) * Math.min((mix.length - i) / fade, 1);
  ffmpeg(['-f', 'f32le', '-ar', String(RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '4', join(out, name + '.ogg')], Buffer.from(mix.buffer));
  console.log(name, seconds + ' s', 'peak', Math.max(...mix.map(Math.abs)).toFixed(2), 'loudest 50 ms', (20 * Math.log10(loudest(mix))).toFixed(1), 'dB');
}
