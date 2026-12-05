shader_type spatial;
// The ground of a cell of the Busan map in the photo-textured set (branch
// art-real-busan). The cell's own small texture says what kind of ground
// every tile is (alpha = kind * 16 / 255, BusanTerrainGeometry.GroundKind)
// and holds the mean colour of that kind (rgb, used far away). Near the
// camera every kind is one of the ground photos of RealPilotEnv, laid out
// in world metres so that streets run on from cell to cell.
//
// Borders: around a point the four nearest tiles are weighed as a smooth
// texture would weigh them, the place is first nudged by a slow noise so
// that a border is not a ruler line with 45 degree steps, and the two kinds
// with the most weight are blended over a narrow band with a darker seam
// (the dirt that gathers along a kerb).
// The next pixel of a tile along x and along z hold what is painted on a
// straight stretch of road there (BusanGroundDetail: where the tile lies
// across its road, how wide the road is, a crossing, a stop line): lines,
// crossings, manholes and grates are drawn from them here, in the same
// draw call.
// Far from the camera the ground fades to `far_color`, the colour of the
// coarse ground beyond the drawn cells, so that no line shows where the
// detailed ground ends.

const int MAX_LAYERS = 56;
const int KINDS = 16;
const int KIND_ROAD_MAJOR = 2;
const int KIND_ROAD_MINOR = 3;
// Paint on the roads (metres): the white line along a kerb lies this far in,
// a line is twice LINE_HALF_M wide, a road this wide has a double middle
// line and a lane to park in along both kerbs.
const float EDGE_LINE_M = 0.45;
const float LINE_HALF_M = 0.065;
const float WIDE_ROAD_M = 10.0;
const float PARK_LANE_M = 2.5;
const float PARK_BAY_M = 6.0;
const float MANHOLE_M = 0.34;
const float MANHOLE_EVERY_M = 23.0;
const float GRATE_EVERY_M = 19.0;

uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform float tiles = 50.0;
uniform int pixels_per_tile = 2;
// A tile in metres, and how far from the camera paint on the roads is drawn.
uniform float tile_m = 1.0;
uniform float paint_to_m = 95.0;
uniform vec3 paint_white : source_color = vec3(0.78, 0.78, 0.75);
uniform vec3 paint_yellow : source_color = vec3(0.82, 0.62, 0.16);
uniform sampler2DArray layers_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 layer_surface[MAX_LAYERS];
uniform float layer_mean[MAX_LAYERS];
// The photo of each kind of ground and what it is multiplied by (the layer's own tint included).
uniform int kind_layer[KINDS];
uniform vec4 kind_tint[KINDS];
// A second photo that grows in patches over a kind of ground (the same layer: none).
uniform int kind_other[KINDS];
uniform vec3 far_color : source_color = vec3(0.3, 0.3, 0.3);
uniform float far_from_m = 110.0;
uniform float far_to_m = 170.0;
uniform float mean_from_m = 40.0;
uniform float mean_to_m = 100.0;
uniform float border_wobble = 0.55;
uniform float detail_strength = 0.6;

#include "vision.gdshaderinc"

varying vec3 world;

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)), dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(cell + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// How much of a pixel a line covers: `half` to both sides of `middle`, a pixel is `blur` wide.
float band(float at, float middle, float half, float blur) {
	return clamp((half - abs(at - middle)) / blur + 0.5, 0.0, 1.0);
}

int kind_of(float alpha) {
	return clamp(int(alpha * 255.0 / 16.0 + 0.5), 0, KINDS - 1);
}

// The photo of a kind of ground at a place of the world.
vec3 photo(int kind, vec2 at, float near) {
	int index = kind_layer[kind];
	vec2 uv = at / layer_surface[index].x;
	vec3 color = texture(layers_tex, vec3(uv, float(index))).rgb;
	// Read again, turned and at another size, where a slow noise says so:
	// no crack comes back every few metres.
	vec3 other = texture(layers_tex, vec3(uv.yx * vec2(-0.61, 0.61) + vec2(0.37, 0.71), float(index))).rgb;
	color = mix(color, other, smoothstep(0.38, 0.62, value_noise(uv * 0.83 + 3.1)));
	if (near > 0.0) {
		float fine = texture(layers_tex, vec3(uv * 4.7 + vec2(0.37, 0.61), float(index))).g / max(layer_mean[index], 0.02);
		color *= mix(1.0, clamp(fine, 0.6, 1.45), near * detail_strength);
	}
	int over = kind_other[kind];
	if (over != index) {
		float grown = smoothstep(0.42, 0.62, value_noise(at * 0.11 + 9.7) * 0.7 + value_noise(at * 0.47 + 2.3) * 0.3);
		if (grown > 0.0) {
			color = mix(color, texture(layers_tex, vec3(at / layer_surface[over].x, float(over))).rgb, grown);
		}
	}
	float patches = value_noise(uv * 0.37) * 0.65 + value_noise(uv * 1.9 + 7.3) * 0.35;
	return color * kind_tint[kind].rgb * (0.80 + 0.40 * patches);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = UV * tiles - vec2(0.5);
	vec2 soft = fwidth(at);
	float far = clamp(max(soft.x, soft.y) * 1.5 - 0.5, 0.0, 1.0);
	vec3 color = texture(ground, UV).rgb;
	float distance_m = length(world - CAMERA_POSITION_WORLD);
	if (far < 1.0) {
		at += (vec2(value_noise(world.xz * 0.7), value_noise(world.xz * 0.7 + 17.0)) - 0.5) * border_wobble
			+ (vec2(value_noise(world.xz * 3.1 + 5.0), value_noise(world.xz * 3.1 + 31.0)) - 0.5) * border_wobble * 0.25;
		ivec2 low = ivec2(floor(at));
		vec2 part = at - floor(at);
		ivec2 last = ivec2(int(tiles) - 1);
		int k00 = kind_of(texelFetch(ground, clamp(low, ivec2(0), last) * pixels_per_tile, 0).a);
		int k10 = kind_of(texelFetch(ground, clamp(low + ivec2(1, 0), ivec2(0), last) * pixels_per_tile, 0).a);
		int k01 = kind_of(texelFetch(ground, clamp(low + ivec2(0, 1), ivec2(0), last) * pixels_per_tile, 0).a);
		int k11 = kind_of(texelFetch(ground, clamp(low + ivec2(1, 1), ivec2(0), last) * pixels_per_tile, 0).a);
		float w00 = (1.0 - part.x) * (1.0 - part.y);
		float w10 = part.x * (1.0 - part.y);
		float w01 = (1.0 - part.x) * part.y;
		float w11 = part.x * part.y;
		// The kind with the most weight, and the next.
		int first = k00;
		float best = w00;
		if (w10 > best) { best = w10; first = k10; }
		if (w01 > best) { best = w01; first = k01; }
		if (w11 > best) { best = w11; first = k11; }
		float first_weight = (k00 == first ? w00 : 0.0) + (k10 == first ? w10 : 0.0) + (k01 == first ? w01 : 0.0) + (k11 == first ? w11 : 0.0);
		int second = first;
		float next = 0.0;
		if (k00 != first && w00 > next) { next = w00; second = k00; }
		if (k10 != first && w10 > next) { next = w10; second = k10; }
		if (k01 != first && w01 > next) { next = w01; second = k01; }
		if (k11 != first && w11 > next) { next = w11; second = k11; }
		float near = 1.0 - smoothstep(3.5, 9.0, distance_m);
		vec3 sharp = photo(first, world.xz, near);
		if (second != first) {
			float second_weight = 1.0 - first_weight;
			float edge = clamp(max(soft.x, soft.y) * 0.75, 0.05, 0.5);
			float blend = smoothstep(0.5 - edge, 0.5 + edge, second_weight);
			if (blend > 0.001) {
				sharp = mix(sharp, photo(second, world.xz, near), blend);
			}
			// The seam: darkest where the two meet.
			sharp *= 1.0 - 0.22 * smoothstep(0.25, 0.5, min(second_weight, first_weight));
		}
		// What is painted on a straight stretch of road (BusanGroundDetail).
		if (pixels_per_tile >= 2 && (first == KIND_ROAD_MAJOR || first == KIND_ROAD_MINOR) && distance_m < paint_to_m) {
			vec2 tile_at = UV * tiles;
			ivec2 tile = clamp(ivec2(floor(tile_at)), ivec2(0), last);
			int marks = int(texelFetch(ground, tile * pixels_per_tile + ivec2(0, 1), 0).a * 255.0 + 0.5);
			if ((marks & 1) != 0) {
				int lay = int(texelFetch(ground, tile * pixels_per_tile + ivec2(1, 0), 0).a * 255.0 + 0.5);
				bool along_x = (marks & 2) != 0;
				vec2 in_tile = tile_at - vec2(tile);
				float width = float((lay >> 4) + 1) * tile_m;
				float across = (float(lay & 15) + (along_x ? in_tile.y : in_tile.x)) * tile_m;
				float along = along_x ? world.x : world.z;
				float along_in = (along_x ? in_tile.x : in_tile.y) * tile_m;
				float blur = max(along_x ? soft.y : soft.x, 0.0005) * tile_m;
				float blur_along = max(along_x ? soft.x : soft.y, 0.0005) * tile_m;
				float inside = step(EDGE_LINE_M, across) * step(across, width - EDGE_LINE_M);
				float white = 0.0;
				float yellow = 0.0;
				if ((marks & 8) == 0) {
					white = max(band(across, EDGE_LINE_M, LINE_HALF_M, blur), band(across, width - EDGE_LINE_M, LINE_HALF_M, blur));
					if (width >= WIDE_ROAD_M) {
						yellow = max(band(across, width * 0.5 - 0.16, LINE_HALF_M, blur), band(across, width * 0.5 + 0.16, LINE_HALF_M, blur));
						// A lane to park in along both kerbs, a tick every bay.
						float kerb = min(across, width - across);
						white = max(white, band(kerb, PARK_LANE_M, LINE_HALF_M, blur));
						white = max(white, band(mod(along, PARK_BAY_M), PARK_BAY_M * 0.5, LINE_HALF_M, blur_along) * step(EDGE_LINE_M, kerb) * step(kerb, PARK_LANE_M));
					} else {
						yellow = band(across, width * 0.5, LINE_HALF_M, blur);
					}
				}
				if ((marks & 4) != 0) {
					white = max(white, band(mod(across - 0.3, 0.9), 0.45, 0.225, blur) * step(0.3, across) * step(across, width - 0.3));
				}
				bool toward_high = (marks & 32) != 0;
				if ((marks & 16) != 0) {
					bool low_half = along_x ? !toward_high : toward_high;
					float half_of = low_half ? step(across, width * 0.5) : step(width * 0.5, across);
					white = max(white, band(along_in, toward_high ? tile_m - 0.3 : 0.3, 0.2, blur_along) * half_of * inside);
				}
				// Worn: paint is thin in patches and where the photo is dark (a crack, a patch of tar).
				float worn = smoothstep(0.2, 0.65, value_noise(world.xz * 1.9 + 11.0) * 0.6 + value_noise(world.xz * 8.3 + 4.0) * 0.4);
				float fade = (1.0 - smoothstep(paint_to_m * 0.6, paint_to_m, distance_m)) * mix(0.3, 0.88, worn);
				sharp = mix(sharp, paint_white * (0.85 + 0.3 * worn), white * fade);
				sharp = mix(sharp, paint_yellow * (0.85 + 0.3 * worn), yellow * fade * (1.0 - white));
				if ((marks & 4) == 0) {
					// A manhole now and then, and a grate along the kerb: where they lie follows from the road.
					float road = floor((along_x ? world.z : world.x) - across + 0.5);
					float block = floor(along / MANHOLE_EVERY_M);
					float pick = fract(sin(dot(vec2(block, road), vec2(12.9898, 78.233))) * 43758.5453);
					vec2 lid = vec2(across - mix(1.4, width - 1.4, pick), along - (block + 0.3 + 0.4 * fract(pick * 7.13)) * MANHOLE_EVERY_M);
					float from_lid = length(lid);
					float cover = clamp((MANHOLE_M - from_lid) / max(blur, blur_along) + 0.5, 0.0, 1.0) * step(0.35, pick);
					if (cover > 0.0) {
						float ribs = 0.75 + 0.25 * step(0.5, fract(lid.x * 7.0)) * step(0.5, fract(lid.y * 7.0));
						float rim = smoothstep(MANHOLE_M - 0.07, MANHOLE_M - 0.04, from_lid);
						sharp = mix(sharp, mix(vec3(0.115, 0.105, 0.095) * ribs, vec3(0.2, 0.2, 0.19), rim), cover * (1.0 - smoothstep(paint_to_m * 0.6, paint_to_m, distance_m)));
					}
					float kerb_m = min(across, width - across);
					float grate = band(kerb_m, 0.24, 0.17, blur) * band(mod(along + 5.0 + road * 3.7, GRATE_EVERY_M), GRATE_EVERY_M * 0.5, 0.4, blur_along);
					if (grate > 0.0) {
						float bars = 0.55 + 0.45 * step(0.5, fract(along * 9.0));
						sharp = mix(sharp, vec3(0.1, 0.1, 0.095) * bars + vec3(0.03), grate * (1.0 - smoothstep(paint_to_m * 0.5, paint_to_m * 0.9, distance_m)));
					}
				}
			}
		}
		// Farther off a photo is only its repeat: its mean colour takes over.
		color = mix(sharp, color, max(far, 0.8 * smoothstep(mean_from_m, mean_to_m, distance_m)));
	}
	float gone = smoothstep(far_from_m, far_to_m, distance_m);
	// What the local player sees (vision.gdshaderinc); the ground is never cut away.
	float ceiling;
	bool cut;
	ALBEDO = mix(color, far_color, gone) * vision_light(world, ceiling, cut);
	ROUGHNESS = mix(0.95, 1.0, gone);
	SPECULAR = mix(0.2, 0.0, gone);
}
