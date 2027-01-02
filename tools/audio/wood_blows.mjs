// Makes the blows of zombies against doors, walls and fences, and those going to pieces (docs/11 §2.34),
// out of recordings from freesound.org (CC0, one by one in CREDITS.md).
//   node tools/audio/wood_blows.mjs <folder with <number>.mp3> [out_dir]     (needs ffmpeg with libvorbis)
import { mix } from './mix_recordings.mjs';

const [recordings, out = 'assets/audio/structure'] = process.argv.slice(2);
if (!recordings) throw new Error('usage: wood_blows.mjs <folder with <number>.mp3> [out_dir]');

// The fist on a door is dull; a knock of wood on wood gives it the edge that carries outside.
mix({
  blow_1: [0.55, -14, [[250539, 3.49, 0, 0], [651473, 0.04, 0, -11]]],
  blow_2: [0.55, -14, [[250539, 8.15, 0, 0], [651473, 0.20, 0, -9]]],
  blow_3: [0.55, -14, [[250539, 12.81, 0, 0], [577276, 3.90, 0, -5]]],
  blow_4: [0.60, -14, [[211450, 12.89, 0, 0], [250539, 10.48, 0, -2]]],
  break_1: [1.60, -12, [[723974, 0.09, 0, 0], [250539, 8.15, 0, -2], [873248, 0.68, 0.06, -9]]],
  break_2: [1.60, -12, [[723974, 0.09, 0, 0], [211450, 12.89, 0, -2], [873248, 3.19, 0.08, -8], [391961, 0.17, 0.12, -7]]],
}, recordings, out);
