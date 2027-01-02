// Mixes short sounds out of pieces of recordings (wood_blows.mjs, garden_sounds.mjs); needs ffmpeg with libvorbis.
import { spawnSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

const RATE = 44100, LEAD_SEC = 0.01;

const ffmpeg = (args, input) => {
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', ...args], { input, maxBuffer: 1 << 28 });
  if (run.status !== 0) throw new Error(String(run.error ?? run.stderr));
  return run.stdout;
};
/** Root mean square of the loudest 50 ms. */
const loudest = (a) => {
  const n = Math.round(0.05 * RATE);
  let sum = 0, most = 0;
  for (let i = 0; i < a.length; i++) { sum += a[i] ** 2 - (i >= n ? a[i - n] ** 2 : 0); most = Math.max(most, sum); }
  return Math.sqrt(most / n);
};
const gain = (db) => 10 ** (db / 20);

/**
 * sounds: name -> [seconds, dB of its loudest 50 ms, layers [freesound number, seconds into it, when it is heard, dB]].
 * recordings: folder with <number>.mp3.
 */
export function mix(sounds, recordings, out) {
  const loaded = {};
  const recording = (id) => loaded[id] ??= (() => {
    const raw = ffmpeg(['-i', join(recordings, id + '.mp3'), '-af', 'aformat=channel_layouts=mono,highpass=f=45', '-ar', String(RATE), '-f', 'f32le', '-']);
    return new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length));
  })();
  mkdirSync(out, { recursive: true });
  for (const [name, [seconds, db, layers]] of Object.entries(sounds)) {
    const mixed = new Float32Array(Math.round(seconds * RATE));
    for (const [id, hit, at, layerDb] of layers) {
      const from = Math.round((hit - LEAD_SEC) * RATE), to = Math.round(at * RATE);
      const piece = recording(id).slice(Math.max(from, 0), from + mixed.length - to);
      const scale = gain(layerDb) / loudest(piece);
      for (let i = 0; i < piece.length; i++) mixed[to + i] += piece[i] * scale * Math.min(i / (0.004 * RATE), 1);
    }
    const scale = gain(db) / loudest(mixed), fade = 0.35 * mixed.length;
    // tanh rounds off the few tops that would clip.
    for (let i = 0; i < mixed.length; i++) mixed[i] = 0.9 * Math.tanh(mixed[i] * scale / 0.9) * Math.min((mixed.length - i) / fade, 1);
    ffmpeg(['-f', 'f32le', '-ar', String(RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '4', join(out, name + '.ogg')], Buffer.from(mixed.buffer));
    console.log(name, seconds + ' s', 'peak', mixed.reduce((m, v) => Math.max(m, Math.abs(v)), 0).toFixed(2), 'loudest 50 ms', (20 * Math.log10(loudest(mixed))).toFixed(1), 'dB');
  }
}
