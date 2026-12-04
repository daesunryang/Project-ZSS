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
// Far from the camera the ground fades to `far_color`, the colour of the
// coarse ground beyond the drawn cells, so that no line shows where the
// detailed ground ends.

const int MAX_LAYERS = 56;
const int KINDS = 16;

uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform float tiles = 50.0;
uniform int pixels_per_tile = 2;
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

varying vec3 world;

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)), dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(cell + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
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
		// Farther off a photo is only its repeat: its mean colour takes over.
		color = mix(sharp, color, max(far, 0.8 * smoothstep(mean_from_m, mean_to_m, distance_m)));
	}
	float gone = smoothstep(far_from_m, far_to_m, distance_m);
	ALBEDO = mix(color, far_color, gone);
	ROUGHNESS = mix(0.95, 1.0, gone);
	SPECULAR = mix(0.2, 0.0, gone);
}
