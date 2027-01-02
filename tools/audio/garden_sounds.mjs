// Makes what is heard at a garden bed and a rain barrel (docs/11 §2.36): a hand in the soil, a plant that
// is picked, water on the soil, water out of the tap. Recordings from freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/garden_sounds.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
import { mix } from './mix_recordings.mjs';

const [recordings, out = 'assets/audio/garden'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: garden_sounds.mjs <folder with <number>.mp3> [out_dir]');

mix({
  // The hand, and under it the dull knock of a shovel in the same soil.
  dig_1: [0.70, -20, [[260130, 17.80, 0, 0], [353907, 1.65, 0.03, -11]]],
  dig_2: [0.70, -20, [[260130, 9.96, 0, 0], [353907, 3.26, 0.02, -12]]],
  dig_3: [0.70, -20, [[260130, 16.15, 0, 0], [353907, 4.99, 0.04, -11]]],
  dig_4: [0.70, -20, [[260130, 16.86, 0, 0], [353907, 1.65, 0.05, -13]]],
  // Leaves that are pushed aside, then roots or a stalk that give way.
  pick_1: [0.65, -20, [[648958, 4.42, 0, 0], [387083, 0.02, 0.10, 1]]],
  pick_2: [0.65, -20, [[648958, 5.38, 0, 0], [387083, 0.02, 0.16, 0]]],
  pick_3: [0.65, -20, [[648958, 5.80, 0, 0], [387083, 0.02, 0.05, 1]]],
  // Out of a small spout, and how it seeps away.
  pour_1: [2.40, -20, [[496739, 2.32, 0, 0], [839096, 5.46, 0, -3]]],
  pour_2: [2.40, -20, [[496739, 3.66, 0, 0], [839096, 14.20, 0, -3]]],
  draw_1: [2.00, -20, [[323003, 10.00, 0, 0]]],
  draw_2: [2.00, -20, [[871007, 1.02, 0, 0]]],
}, recordings, out);
