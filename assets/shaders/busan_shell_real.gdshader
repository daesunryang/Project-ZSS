shader_type spatial;
render_mode cull_back;
// The storeys of a building of the Busan map in the photo-textured set
// (branch art-real-busan): one unit box per instance, as BusanTerrainVisuals
// draws them, with the wall photo of the building's cladding and windows
// that lie RECESS_M behind the wall (the frame and the glass move against
// the opening as the camera moves). No texture of its own: the layers of
// RealPilotEnv.
//
// Instance colour: rgb tint, a = wall layer / 255.
// INSTANCE_CUSTOM: x storeys above the first, y width (m), z depth (m),
// w = 1 (this box hides the player: cut open) + 2 * style + 8 * the number
// of its lowest storeys above the first whose windows are real geometry
// (BusanKit): there the wall is cut open and nothing is drawn in the hole.
// Styles (BusanBuildingLook.Style): 0 home, 1 apartment, 2 shop. The sizes
// below are the same numbers as BusanKit.STYLE_*.

const int MAX_LAYERS = 56;
const float RECESS_M = 0.11;
const float FRAME_M = 0.06;
const vec3 STYLE_BAY_WINDOW[3] = vec3[3](vec3(2.4, 1.5, 1.2), vec3(3.0, 2.1, 1.5), vec3(3.0, 2.0, 1.6));
const float STYLE_SILL[3] = float[3](0.95, 0.75, 0.7);
const vec3 STYLE_FRAME[3] = vec3[3](vec3(0.80, 0.80, 0.77), vec3(0.62, 0.63, 0.62), vec3(0.16, 0.14, 0.12));
const float MAX_FILL = 0.86;

uniform sampler2DArray layers_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 layer_surface[MAX_LAYERS];
uniform vec4 layer_tint[MAX_LAYERS];
uniform int roof_layer = 0;
uniform int reveal_layer = 0;
uniform float storey_m = 2.8;
uniform vec3 glass_sky : source_color = vec3(0.37, 0.42, 0.48);
uniform vec3 glass_room : source_color = vec3(0.035, 0.04, 0.045);
uniform vec3 glass_curtain : source_color = vec3(0.34, 0.33, 0.30);
uniform vec3 focus_position = vec3(0.0);
uniform float cutout_radius = 0.0;

#include "vision.gdshaderinc"

varying vec3 local_position;
varying vec3 local_normal;
varying vec3 vision_at;
varying flat vec4 extent;
varying flat int layer;
varying flat vec3 size_m;
varying vec3 eye_m;

float hash_of(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_of(cell), hash_of(cell + vec2(1.0, 0.0)), f.x), mix(hash_of(cell + vec2(0.0, 1.0)), hash_of(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local_position = VERTEX + vec3(0.5);
	local_normal = NORMAL;
	extent = INSTANCE_CUSTOM;
	layer = clamp(int(COLOR.a * 255.0 + 0.5), 0, MAX_LAYERS - 1);
	COLOR.a = 1.0;
	size_m = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	eye_m = ((inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX) * size_m;
	vision_at = vision_point((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(MODEL_NORMAL_MATRIX * NORMAL + vec3(0.0, 1.0e-6, 0.0)));
}

void fragment() {
	// The cutaway (vision.gdshaderinc), first: the depth pass only does this.
	// Not in the shadow pass: the storeys above still shade the room.
	if (!IN_SHADOW_PASS && vision_cuts((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	float flags = floor(extent.w + 0.5);
	if (cutout_radius > 0.0 && mod(flags, 2.0) > 0.5) {
		vec3 focus_view = (VIEW_MATRIX * vec4(focus_position, 1.0)).xyz;
		if (focus_view.z < 0.0 && VERTEX.z > focus_view.z) {
			vec2 offset = VERTEX.xy / -VERTEX.z - focus_view.xy / -focus_view.z;
			if (dot(offset, offset) < cutout_radius * cutout_radius) {
				discard;
			}
		}
	}
	int style = clamp(int(mod(floor(flags / 2.0), 4.0)), 0, 2);
	float kit_storeys = floor(flags / 8.0);
	vec3 p = local_position * size_m;
	vec3 color;
	vec3 glow = vec3(0.0);
	float rough = layer_surface[layer].z;
	if (local_normal.y > 0.5) {
		// The roof slab: its waterproofing, darker toward the parapet.
		color = texture(layers_tex, vec3(p.xz / layer_surface[roof_layer].x, float(roof_layer))).rgb * layer_tint[roof_layer].rgb;
		float edge = min(min(p.x, size_m.x - p.x), min(p.z, size_m.z - p.z));
		color *= mix(0.6, 1.0, smoothstep(0.1, 0.5, edge));
		rough = layer_surface[roof_layer].z;
	} else {
		bool faces_x = abs(local_normal.x) > 0.5;
		float run = faces_x ? size_m.z : size_m.x;
		float across = faces_x ? p.z : p.x;
		float outward = faces_x ? sign(local_normal.x) : sign(local_normal.z);
		vec3 wall = texture(layers_tex, vec3(vec2(across, -p.y) / layer_surface[layer].x, float(layer))).rgb * layer_tint[layer].rgb * COLOR.rgb;
		// Rain streaks under the parapet and soot toward the ground.
		float from_top = size_m.y - p.y;
		wall *= mix(0.86, 1.0, smoothstep(0.0, 0.9, from_top + 0.5 * value_noise(vec2(across * 2.3, 0.0))));
		color = wall;
		vec3 pick = STYLE_BAY_WINDOW[style];
		float bays = max(round(run / pick.x), 1.0);
		float pitch = run / bays;
		// Storeys are counted down from the roof, so the windows of the
		// storeys above the first stand where BusanKit stands its own.
		float storey_from_top = floor(from_top / storey_m);
		float storey = floor(extent.x + 0.5) - 1.0 - storey_from_top;
		float above_floor = storey_m - (from_top - storey_from_top * storey_m);
		vec2 half_hole = vec2(min(pick.y, MAX_FILL * pitch), pick.z) * 0.5;
		float bay = floor(across / pitch);
		vec2 q = vec2(across - (bay + 0.5) * pitch, above_floor - STYLE_SILL[style] - half_hole.y);
		vec2 soft = max(fwidth(q), vec2(0.0005));
		if (storey >= 0.0) {
			vec2 in_hole2 = vec2(1.0) - smoothstep(half_hole - soft, half_hole + soft, abs(q));
			float in_hole = in_hole2.x * in_hole2.y;
			if (storey < kit_storeys) {
				if (in_hole > 0.5) {
					discard;
				}
			} else {
				// What lies RECESS_M behind the wall, seen through the opening.
				vec3 eye = normalize(eye_m);
				vec2 slide = vec2(faces_x ? eye.z : eye.x, eye.y) / max((faces_x ? eye.x : eye.z) * outward, 0.25) * RECESS_M;
				vec2 inner = q - slide;
				vec2 inside2 = vec2(1.0) - smoothstep(half_hole - soft, half_hole + soft, abs(inner));
				float inside = inside2.x * inside2.y;
				vec2 glass2 = vec2(1.0) - smoothstep(half_hole - FRAME_M - soft, half_hole - FRAME_M + soft, abs(inner));
				float bar = 1.0 - smoothstep(FRAME_M * 0.45 - soft.x, FRAME_M * 0.45 + soft.x, abs(style == 1 ? abs(inner.x) - half_hole.x / 3.0 : inner.x));
				float glass = glass2.x * glass2.y * (1.0 - bar);
				vec2 cell = vec2(bay, storey) + round(size_m.xz * 7.0) + vec2(faces_x ? 13.0 : 0.0, outward);
				float chance = hash_of(cell);
				// The pane: a dim room, a curtain on some, the sky in it.
				vec2 behind = inner - vec2(faces_x ? eye.z : eye.x, eye.y) * 0.5;
				float drawn = chance > 0.55 ? smoothstep(0.20, 0.24, abs(fract(behind.x * 0.8 + 0.5) - 0.5)) : (chance > 0.3 ? 1.0 : 0.0);
				float fold = 0.8 + 0.2 * sin(behind.x * 90.0);
				vec3 room = glass_room * (1.0 + 2.2 * step(0.3, fract(chance * 5.0)) * smoothstep(0.2, 0.7, value_noise(behind * vec2(1.7, 1.1) + cell)));
				vec3 pane = mix(room, glass_curtain * fold, drawn * 0.8);
				float lift = eye.y + 0.35 * abs(faces_x ? eye.x : eye.z);
				float skyline = 0.12 + 0.2 * value_noise(vec2(across * 0.9 + (faces_x ? eye.z : eye.x) * 3.0, storey));
				float sky = smoothstep(skyline - 0.06, skyline + 0.10, lift);
				float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
				vec3 pane_glow = glass_sky * (0.07 + 0.25 * sky + 0.5 * fresnel) * mix(0.55, 1.0, sky);
				// The reveal: the top one lies in shade.
				vec3 reveal = texture(layers_tex, vec3(vec2(across, -p.y) / layer_surface[reveal_layer].x, float(reveal_layer))).rgb * layer_tint[reveal_layer].rgb * (inner.y > half_hole.y ? 0.5 : 0.78);
				vec3 hole = mix(reveal, mix(STYLE_FRAME[style], pane, glass), inside);
				// Far away a window is smaller than a few pixels: its mean.
				float far = clamp(max(soft.x, soft.y) * 6.0 - 0.5, 0.0, 1.0);
				color = mix(wall, hole, in_hole);
				glow = pane_glow * in_hole * inside * glass * (1.0 - far * 0.5);
				rough = mix(rough, 0.12, in_hole * inside * glass);
				// The sill: a pale ledge under the opening.
				float sill = (1.0 - smoothstep(half_hole.x + 0.06 - soft.x, half_hole.x + 0.06 + soft.x, abs(q.x))) * step(-half_hole.y - 0.07, q.y) * step(q.y, -half_hole.y);
				color = mix(color, vec3(0.42, 0.42, 0.40), sill * (1.0 - far));
			}
			if (style == 1) {
				// The edge of every floor slab shows on a panel building.
				color *= mix(0.82, 1.0, smoothstep(0.08, 0.12, above_floor));
			} else if (style == 2 && storey >= kit_storeys) {
				// Shops hang a board under some of their windows.
				float board_pick = hash_of(vec2(bay, storey) + round(size_m.xz * 3.0) + vec2(outward, faces_x ? 5.0 : 0.0));
				if (board_pick > 0.8 && above_floor > 0.12 && above_floor < 0.58 && abs(q.x) < half_hole.x) {
					vec3 board = 0.5 + 0.5 * cos(6.2831 * (board_pick * 7.0 + vec3(0.0, 0.33, 0.67)));
					color = mix(vec3(0.5), board, 0.35) * 0.5;
				}
			}
		} else {
			// The first storey of a building far away (its real walls are
			// known only near the player): a plinth, and a dark shop front.
			float height = p.y;
			color *= mix(0.75, 1.0, smoothstep(0.3, 0.5, height));
			if (style == 2 && height > 0.6 && height < 2.3 && abs(q.x) < pitch * 0.42) {
				color = mix(color, vec3(0.06, 0.07, 0.08), 0.85);
			}
		}
	}
	// What the local player sees (vision.gdshaderinc).
	float lit = vision_light(vision_at);
	ALBEDO = color * lit;
	EMISSION = glow * lit;
	ROUGHNESS = rough;
}
