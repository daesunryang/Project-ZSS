// Cuts the sounds of the guns (docs/11 §2.31) out of "The Free Firearm Sound Library" (CC0,
// CREDITS.md): one shot each, one channel, evened out, and what a suppressor leaves of it.
// The handling sounds are the quiet ones between two shots of the same recordings.
//   node tools/audio/gun_sounds.mjs <Prepared SFX Library> [out_dir]     (needs ffmpeg with libvorbis)
import { spawnSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

const [library, out = 'assets/audio/firearm'] = process.argv.slice(2);
if (!library) throw new Error('usage: gun_sounds.mjs <Prepared SFX Library> [out_dir]');

// name: [recording, gain dB, can be suppressed, seconds at which its shots begin]. A recording is
// all peak and no body; an ear closes at a shot, which the gain into the limiter stands for
// (less of it for guns that fire bursts: their shots add up).
const SHOTS = {
  pistol_9mm: ['Walther PPQ/X_39P', 26, true, [1.405, 6.44, 10.66]],
  smg_9mm: ['Carl Gustav M45/G_31P', 20, true, [0.31, 3.5, 6.725]],
  pistol_45: ['1911/A_42P', 26, true, [0.94, 5.0]],
  revolver_357: ['Smith & Wesson 642/V_27P', 28, true, [0.805, 6.215]],
  rifle_556: ['AR-15/D_32P', 21, true, [0.7, 5.645]],
  rifle_762x39: ['AK-47/C_28P', 21, true, [0.61, 3.255, 6.02]],
  rifle_308: ['Tikka/W_29P', 28, true, [0.575, 5.66]],
  rifle_lever: ['Marlin 336/I_22P', 28, false, [0.74, 7.0]],
  shotgun_pump: ['Nova/O_21P', 28, true, [0.43, 3.465]],
  shotgun_double: ['CD/H_21P', 28, false, [0.46, 3.075]],
};
// name: [recording, from, seconds, gain dB]: a pump shotgun worked by hand (slam: only its
// end, for a bolt that a spring throws forward), a hammer cocked.
const HANDLING = {
  back: ['Model 12/K_22P', 3.265, 0.17, 30],
  forward: ['Model 12/K_22P', 4.70, 0.2, 30],
  seat: ['Model 12/K_22P', 4.2, 0.17, 30],
  round: ['Model 12/K_22P', 3.84, 0.09, 42],
  click: ['Ruger Single Six/S_14P', 2.94, 0.07, 38],
  slam: ['Model 12/K_22P', 4.795, 0.11, 30],
};
const SHOT_SEC = 1.7, SUPPRESSED_SEC = 0.5, SUPPRESSED_GAIN = 12;

function cut(recording, from, sec, filters, name) {
  const run = spawnSync('ffmpeg', ['-v', 'error', '-y', '-ss', String(Math.max(from, 0)), '-t', String(sec), '-i', join(library, recording + '.wav'),
    '-af', ['pan=mono|c0=c0', ...filters, 'aresample=44100'].join(','), '-c:a', 'libvorbis', '-q:a', '4', '-map_metadata', '-1', '-bitexact', join(out, name + '.ogg')], { encoding: 'utf8' });
  if (run.status !== 0) throw new Error(`${name}: ${run.error ?? run.stderr}`);
}

mkdirSync(out, { recursive: true });
for (const [name, [recording, gain, suppressed, begins]] of Object.entries(SHOTS)) {
  begins.forEach((at, i) => {
    const even = (db) => [`volume=${db}dB`, 'alimiter=limit=0.84:attack=1:release=60:level=disabled'];
    cut(recording, at - 0.008, SHOT_SEC, ['highpass=f=40', ...even(gain), `afade=t=out:st=0.5:d=${SHOT_SEC - 0.5}:curve=qsin`], `${name}_${i + 1}`);
    if (suppressed) cut(recording, at - 0.008, SUPPRESSED_SEC, ['highpass=f=90', 'lowpass=f=1500', 'lowpass=f=2600', ...even(SUPPRESSED_GAIN), `afade=t=out:st=0.03:d=${SUPPRESSED_SEC - 0.03}:curve=cub`], `${name}_suppressed_${i + 1}`);
  });
}
for (const [name, [recording, from, sec, gain]] of Object.entries(HANDLING)) {
  cut(recording, from, sec, ['highpass=f=350', `volume=${gain}dB`, 'alimiter=limit=0.7:attack=0.5:release=30:level=disabled', 'afade=t=in:d=0.004', `afade=t=out:st=${(sec * 0.6).toFixed(3)}:d=${(sec * 0.4).toFixed(3)}`], name);
}
console.log('done');
