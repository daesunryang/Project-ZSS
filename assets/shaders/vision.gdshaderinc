// What the local player sees (docs/11 §2.22, scripts/presentation/vision/).
// Two small pictures, one texel a tile, set by VisionPresenter as global
// uniforms, so every surface reads the same ones and no draw call is added:
//   vision_sight_tex  around the player's tile: 1 where a straight line of
//                     sight reaches the tile;
//   vision_map_tex    around a slower middle: r 1 in the open / 0 inside a
//                     building, g how bright the inside is while out of view
//                     (never seen, or seen before), b 1 on the building the
//                     player stands in (and the ring of its outer walls),
//                     a the height (world y) up to which the tile is darkened
//                     from outside (the ceiling of a ground floor).
// vertex() or fragment(): vision_at = vision_point(world position, world normal);
// fragment(): float lit = vision_light(vision_at);
//             then ALBEDO (and EMISSION) *= lit.
// vision_ceiling(vision_at): the height (world y) of the ceiling of the
// ground floor there, VISION_OPEN_CEILING and more in the open; glass below
// the ceiling of a building is glass one looks through (vision_glass_streak).
//
// The cutaway (2026-12-06 "다듬어줘"): while the player is inside a building,
// what of it stands between the camera and the player is cut off at a height
// (vision_cuts). Only the surfaces that can stand there discard: walls, doors,
// cladding and the details of the buildings (RealPilotEnv.wall_material,
// cut_material, parts_material) and the storeys above (busan_shell_real). The
// plain opaque surface (furniture, floors) never does, so its depth and
// shadow passes stay as cheap as before. vision_cuts reads no picture and is
// not used in the shadow pass: light and shadow stay as they were.

global uniform sampler2D vision_sight_tex : filter_linear, repeat_disable;
global uniform sampler2D vision_map_tex : filter_linear, repeat_disable;
// xy: world metres of the corner of the first tile, z: 1 / (side in metres),
// w: 1 while the player stands inside a building.
global uniform vec4 vision_sight;
// xy, z: the same for the map picture, w: 1 when all this is switched on.
global uniform vec4 vision_map;
// xy: the player (world x, z), zw: the way the camera looks along the ground.
global uniform vec4 vision_eye;
// x: cosine of half the angle of view, y: the near circle (metres),
// z: brightness of the open while out of view (1 while the player is outside).
global uniform vec4 vision_view;
// x: what is higher than this (world y) is cut away on the player's own
// building, yz: the way from the player to the camera along the ground,
// w: how far that way the cut starts (metres).
global uniform vec4 vision_cut;
// The building the player stands in and the ring of its outer walls, in
// world metres: xy the low corner (x, z), zw the high corner.
global uniform vec4 vision_own;

// The map picture has this and more as the ceiling of a tile in the open.
const float VISION_OPEN_CEILING = 5000.0;
// vision_cut.x from this on: nothing is cut (the player is not inside a building).
const float VISION_NO_CUT = 1.0e8;
// Brightness out of view from this on: nothing to darken there.
const float VISION_FULL = 0.999;
// A wall is judged by the tile it faces, this far in front of it (metres).
const float VISION_WALL_OFFSET_M = 0.3;
// How soft the edge of the angle of view is (in cosine) and of the near circle (metres).
const float VISION_ANGLE_SOFT = 0.1;
const float VISION_NEAR_SOFT_M = 0.6;

// x, z: where the pictures are read for this vertex; y: its height.
vec3 vision_point(vec3 world, vec3 world_normal) {
	return vec3(world.x + world_normal.x * VISION_WALL_OFFSET_M, world.y, world.z + world_normal.z * VISION_WALL_OFFSET_M);
}

// True where the cutaway is on at a point (world), whatever its height: on
// the player's own building (the rectangle vision_own) and on the camera's
// side of the player. Reads no picture.
bool vision_in_cutaway(vec3 world) {
	return vision_cut.x < VISION_NO_CUT && world.x > vision_own.x && world.z > vision_own.y && world.x < vision_own.z && world.z < vision_own.w
		&& dot(world.xz - vision_eye.xy, vision_cut.yz) > vision_cut.w;
}

// True where the cutaway takes a point (world) of a surface that can be cut
// away: in the cutaway and higher than the cut.
bool vision_cuts(vec3 world) {
	return world.y > vision_cut.x && vision_in_cutaway(world);
}

// The ceiling of the ground floor at a point (see above), far below anything while all this is off.
float vision_ceiling(vec3 at) {
	if (vision_map.w < 0.5) {
		return -1.0e9;
	}
	return textureLod(vision_map_tex, (at.xz - vision_map.xy) * vision_map.z, 0.0).a;
}

// How bright a fragment is drawn (multiply the colour by it).
float vision_light(vec3 at) {
	if (vision_map.w < 0.5) {
		return 1.0;
	}
	// (textureLod: the pictures have one level, and the second one is only read where it is needed.)
	vec4 map = textureLod(vision_map_tex, (at.xz - vision_map.xy) * vision_map.z, 0.0);
	vec2 to = at.xz - vision_eye.xy;
	float unseen = mix(map.g, vision_view.z, map.r);
	if (unseen > VISION_FULL || (vision_sight.w < 0.5 && at.y > map.a)) {
		// The open seen from the open, and from outside the roofs and the
		// storeys above a ground floor: as they always were.
		return 1.0;
	}
	float sight = textureLod(vision_sight_tex, (at.xz - vision_sight.xy) * vision_sight.z, 0.0).r;
	float distance_m = length(to);
	float facing = dot(to, vision_eye.zw) / max(distance_m, 0.001);
	float view = max(smoothstep(vision_view.x - VISION_ANGLE_SOFT, vision_view.x + VISION_ANGLE_SOFT, facing),
		1.0 - smoothstep(vision_view.y - VISION_NEAR_SOFT_M, vision_view.y + VISION_NEAR_SOFT_M, distance_m));
	return mix(unseen, 1.0, sight * view);
}

// Glass one looks through, without a pass of its own (2026-12-06 "다듬어줘":
// a clean opening, no pattern of dots): of a pane only two thin slanted
// streaks of light are drawn, the rest is let through. `pane`: the point on
// the pane in metres (x along it, y along its height). Returns 1 on a streak,
// 0 where one looks through.
const float VISION_STREAK_REPEAT_M = 1.4;
const float VISION_STREAK_SLANT = 0.7;
const float VISION_STREAK_WIDE_M = 0.022;
const float VISION_STREAK_THIN_M = 0.008;
const float VISION_STREAK_GAP_M = 0.075;
float vision_glass_streak(vec2 pane) {
	float across = fract((pane.x + pane.y * VISION_STREAK_SLANT) / VISION_STREAK_REPEAT_M) * VISION_STREAK_REPEAT_M;
	return max(step(across, VISION_STREAK_WIDE_M), step(abs(across - VISION_STREAK_GAP_M), VISION_STREAK_THIN_M * 0.5));
}
// What a streak looks like: pale, with the sky in it.
const vec3 VISION_STREAK_COLOR = vec3(0.62, 0.66, 0.68);
// The top a cut wall is left with (seen inside the cut wall): dark.
const vec3 VISION_CAP_COLOR = vec3(0.045, 0.043, 0.04);
