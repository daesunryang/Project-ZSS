// Makes the padlock of a storage box closing and opening (docs/11 §2.37), out of recordings from
// freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/padlock_sounds.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
import { mix } from './mix_recordings.mjs';

const [recordings, out = 'assets/audio/padlock'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: padlock_sounds.mjs <folder with <number>.mp3> [out_dir]');

// Closing: the shackle goes in, then it snaps. Opening: the key turns, then it comes out.
mix({
  lock_1: [0.60, -20, [[342618, 0.22, 0, 0]]],
  lock_2: [0.50, -20, [[342619, 0.28, 0, 0]]],
  unlock_1: [0.80, -22, [[632480, 0.06, 0, 0]]],
  unlock_2: [0.95, -22, [[632480, 0.06, 0, 0], [342631, 0.10, 0.55, -5]]],
}, recordings, out);
