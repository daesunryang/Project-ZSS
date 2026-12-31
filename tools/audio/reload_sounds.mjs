// Cuts what the hands are heard doing on every gun that is no pistol or revolver (docs/11 §2.31)
// out of recordings from freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/reload_sounds.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
import { spawnSync } from 'node:child_process';
import { join } from 'node:path';

const [recordings, out = 'assets/audio/firearm'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: reload_sounds.mjs <folder with <number>.mp3> [out_dir]');

const RATE = 44100, TOP = 0.7, BENT = 1.4;
// What is done: [seconds before the hit (GunSounds.LEAD_SEC and what is heard at once), seconds
// after it, dB of its loudest 50 ms, close to what the plain sounds have].
const DONE = {
  out: [0.02, 0.26, -21], click: [0.02, 0.24, -21], round: [0.10, 0.22, -20], seat: [0.08, 0.26, -18],
  back: [0.10, 0.16, -18], forward: [0.15, 0.22, -17], slam: [0.03, 0.25, -16], shut: [0.08, 0.22, -18],
};
// kind of gun: { what is done: [freesound number, seconds of the hit in each take] }
const GUNS = {
  rifle: { out: [263513, 0.245, 2.281], seat: [263513, 1.58, 2.9], back: [263513, 3.53], slam: [263513, 3.668, 4.276] },
  smg: { out: [628693, 0.035], seat: [628693, 1.1], back: [628693, 1.838], slam: [628693, 2.177], forward: [628693, 2.177] },
  bolt: { click: [370345, 0.13, 7.67, 9.43], back: [370345, 0.485, 8.0, 9.84], forward: [370345, 0.87, 8.34, 10.16], shut: [370345, 1.21, 8.725, 10.47], round: [508747, 12.855, 15.69, 18.64] },
  lever: { back: [142895, 3.875, 6.845], forward: [142895, 4.165, 19.635] },
  pump: { round: [673317, 1.588, 4.41, 7.107], back: [755495, 0.195, 4.79], forward: [755495, 0.41, 4.985] },
  double: { click: [52202, 0.37], round: [673317, 9.675], seat: [52202, 5.39] },
};

const ffmpeg = (args, input) => {
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', ...args], { input, maxBuffer: 1 << 28 });
  if (run.status !== 0) throw new Error(String(run.error ?? run.stderr));
  return run.stdout;
};
const heard = {};
function recording(id) {
  if (!heard[id]) {
    const raw = ffmpeg(['-i', join(recordings, id + '.mp3'), '-af', 'aformat=channel_layouts=mono,highpass=f=150,highpass=f=150', '-ar', String(RATE), '-f', 'f32le', '-']);
    heard[id] = new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length));
  }
  return heard[id];
}

function cut(id, near, [before, after, level]) {
  const x = recording(id), span = Math.round(0.01 * RATE);
  let hit = Math.round(near * RATE);
  for (let i = hit - span, end = hit + span; i < end; i++) if (Math.abs(x[i]) > Math.abs(x[hit])) hit = i;
  const n = Math.round((before + after) * RATE), from = hit - Math.round(before * RATE), fade = 0.5 * after * RATE;
  const y = Float32Array.from({ length: n }, (_, i) => (x[from + i] ?? 0) * Math.min(1, i / (0.006 * RATE)) * Math.min(1, (n - i) / fade) ** 2);
  const w = Math.round(0.05 * RATE);
  let most = 0, sum = 0;
  for (let i = 0; i < n; i++) { sum += y[i] ** 2 - (i >= w ? y[i - w] ** 2 : 0); most = Math.max(most, sum); }
  // A single sharp hit would stand out of it: its top is bent over, though not by more than BENT.
  const peak = Math.max(...y.map(Math.abs)) / TOP, gain = Math.min(10 ** (level / 20) / Math.sqrt(most / w), BENT / peak);
  return { hit: hit / RATE, y: y.map((v) => TOP * Math.tanh(v * gain / TOP)), bent: 20 * Math.log10(peak * gain) };
}

for (const [gun, sounds] of Object.entries(GUNS)) for (const [done, [id, ...hits]] of Object.entries(sounds)) hits.forEach((near, i) => {
  const { hit, y, bent } = cut(id, near, DONE[done]), name = `${gun}_${done}` + (hits.length > 1 ? `_${i + 1}` : '');
  ffmpeg(['-f', 'f32le', '-ar', String(RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', '4', '-map_metadata', '-1', '-bitexact', join(out, name + '.ogg')], Buffer.from(y.buffer));
  console.log(name.padEnd(17), id, hit.toFixed(3), `top ${bent.toFixed(1)} dB`);
});
