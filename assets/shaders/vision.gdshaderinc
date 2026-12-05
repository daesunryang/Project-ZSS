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
// vertex():   vision_at = vision_point(world position, world normal);
// fragment(): float ceiling; bool cut;
//             float lit = vision_light(vision_at, ceiling, cut);
//             then ALBEDO (and EMISSION) *= lit.
// `cut`: the fragment is of a wall of the player's own building that stands
// between the camera and the player: a shader that discards anyway discards
// it. The plain opaque shader never discards and reads no picture in
// vertex() (its depth and shadow passes stay cheap): it lowers the vertices
// instead, vision_lowered() in vertex(), within the rectangle vision_own.
// `ceiling`: the height (world y) of the ceiling of the ground floor there,
// VISION_OPEN_CEILING and more in the open; glass below the ceiling of a
// building is glass one looks through (vision_glass_keeps).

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

// vertex(): the height (world y) a vertex at `world` is drawn at: lowered to
// the cut where the cut takes it away, else its own. Only for vision_cut.x < VISION_NO_CUT.
float vision_lowered(vec3 world) {
	bool own = world.x > vision_own.x && world.z > vision_own.y && world.x < vision_own.z && world.z < vision_own.w;
	return own && world.y > vision_cut.x && dot(world.xz - vision_eye.xy, vision_cut.yz) > vision_cut.w ? vision_cut.x : world.y;
}

// How bright a fragment is drawn (multiply the colour by it).
float vision_light(vec3 at, out float ceiling, out bool cut) {
	ceiling = -1.0e9;
	cut = false;
	if (vision_map.w < 0.5) {
		return 1.0;
	}
	// (textureLod: the pictures have one level, and the second one is only read where it is needed.)
	vec4 map = textureLod(vision_map_tex, (at.xz - vision_map.xy) * vision_map.z, 0.0);
	ceiling = map.a;
	vec2 to = at.xz - vision_eye.xy;
	cut = map.b > 0.5 && at.y > vision_cut.x && dot(to, vision_cut.yz) > vision_cut.w;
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

// Glass one looks through, without a pass of its own: of a pane `cover` (0 .. 1)
// of the pixels are kept and the rest let through. True: keep this pixel.
bool vision_glass_keeps(float cover, vec2 pixel) {
	return cover > fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
