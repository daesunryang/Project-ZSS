// Shared body of the step 2 environment pilot surfaces (branch art-real-env).
// One material draws every opaque pilot piece: the textures are layers of one
// array, and each vertex carries its layer in the vertex colour alpha
// (layer / 255). Vertex colour RGB times the instance colour tints the texture.
//
// Pieces are drawn stretched (a 1 m facade scaled to the wall run, a unit roof
// scaled to the house), so "box" layers are projected in local metres after the
// instance scale instead of using mesh UVs. Their UV channels are free and can
// carry a metric offset: UV2.y == 0.5 marks a vertex whose (UV.x, UV.y, UV2.x)
// is added to its position in metres after the scale, so trims keep their
// thickness on any house size. UV2.y == 0.25 marks flat ground: world XZ.
//
// Branch art-real-busan: a second look at the same texture from near (the
// 512 px layers were blurred close up), a second read of the ground photo
// that breaks its repeat, glass with a room behind it and the sky in it.
// RP_PARTS (realpilot_env_parts.gdshader): the merged details of the
// buildings of one cell of the Busan map. UV2.y == 0.75 marks a vertex of a
// building; UV2.x is the number of that building in its cell. The instance
// names the buildings that are taken away (the player stands in one) and the
// buildings that are cut open around the line from the camera to the player.

const int MAX_LAYERS = 56;
const float FLAG_METRIC = 0.5;
const float FLAG_WORLD = 0.25;
const float FLAG_PART = 0.75;
// The second look: from here (metres from the camera) it fades in, and how
// many times finer than the first it is.
const float DETAIL_FAR_M = 9.0;
const float DETAIL_NEAR_M = 3.5;
const float DETAIL_SCALE = 4.7;
// The room behind a pane of glass is this deep (metres).
const float GLASS_ROOM_M = 0.55;

uniform sampler2DArray layers_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// x: metres per repeat, y: 0 mesh UV / 1 box, z: roughness, w: metallic
uniform vec4 layer_surface[MAX_LAYERS];
// rgb: tint, a: 0 texture / 1 texture turned a quarter / 2 glass / 3 plain colour
uniform vec4 layer_tint[MAX_LAYERS];
// The mean green of a layer's texture (the second look is divided by it).
uniform float layer_mean[MAX_LAYERS];
uniform vec3 glass_sky : source_color = vec3(0.37, 0.42, 0.48);
uniform vec3 glass_room : source_color = vec3(0.035, 0.04, 0.045);
uniform vec3 glass_curtain : source_color = vec3(0.34, 0.33, 0.30);
uniform float detail_strength = 0.75;
uniform float ground_mix = 1.0;
#ifdef RP_PARTS
instance uniform vec4 part_hide = vec4(-1.0);
instance uniform vec4 part_cut = vec4(-1.0);
uniform vec3 focus_position = vec3(0.0);
uniform float cutout_radius = 0.0;
varying float part_is_cut;
#endif

varying flat int layer;
varying float ground;
varying vec3 pane;
varying flat vec2 origin;
// Towards the camera, in the axes of `pane` (x along the wall, y down, z out of it).
varying vec3 pane_eye;

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)), dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(cell + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	layer = clamp(int(COLOR.a * 255.0 + 0.5), 0, MAX_LAYERS - 1);
	COLOR.a = 1.0;
	ground = 0.0;
	pane_eye = vec3(0.0, 0.0, 1.0);
	origin = floor(MODEL_MATRIX[3].xz);
	vec4 surface = layer_surface[layer];
#ifdef RP_PARTS
	part_is_cut = 0.0;
	if (abs(UV2.y - FLAG_PART) < 0.01) {
		float part = floor(UV2.x + 0.5);
		if (part == part_hide.x || part == part_hide.y || part == part_hide.z || part == part_hide.w) {
			VERTEX = vec3(0.0);
		}
		if (part == part_cut.x || part == part_cut.y || part == part_cut.z || part == part_cut.w) {
			part_is_cut = 1.0;
		}
	}
#endif
	if (abs(UV2.y - FLAG_WORLD) < 0.01) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		UV = world.xz / surface.x;
		ground = 1.0;
	} else if (surface.y > 0.5) {
		vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		// A hidden roof is scaled to nothing: keep it collapsed.
		float shown = step(0.001, scale.x);
		scale = max(scale, vec3(0.0001));
		if (abs(UV2.y - FLAG_METRIC) < 0.01) {
			VERTEX += vec3(UV.x, UV.y, UV2.x) / scale * shown;
		}
		vec3 p = VERTEX * scale;
		vec3 n = normalize(NORMAL / scale);
		vec3 a = abs(n);
		vec2 uv;
		// Towards the camera in the piece's own axes, in metres.
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz * scale - p;
		if (a.y >= a.x && a.y >= a.z) {
			// Tops and roof slopes: rows run along the ridge, V runs down the slope.
			float along_slope = 1.0 / max(a.y, 0.35);
			uv = a.x > a.z ? vec2(p.z, p.x * sign(n.x) * along_slope) : vec2(p.x, p.z * (n.z < 0.0 ? -1.0 : 1.0) * along_slope);
		} else if (a.x > a.z) {
			uv = vec2(p.z, -p.y);
			pane_eye = vec3(eye.z, -eye.y, eye.x * sign(n.x));
		} else {
			uv = vec2(p.x, -p.y);
			pane_eye = vec3(eye.x, -eye.y, eye.z * sign(n.z));
		}
		pane = vec3(uv, 0.0);
		UV = (layer_tint[layer].a > 0.5 && layer_tint[layer].a < 1.5 ? uv.yx : uv) / surface.x;
	}
}

void fragment() {
#ifdef RP_PARTS
	if (cutout_radius > 0.0 && part_is_cut > 0.5) {
		vec3 focus_view = (VIEW_MATRIX * vec4(focus_position, 1.0)).xyz;
		if (focus_view.z < 0.0 && VERTEX.z > focus_view.z) {
			vec2 offset = VERTEX.xy / -VERTEX.z - focus_view.xy / -focus_view.z;
			if (dot(offset, offset) < cutout_radius * cutout_radius) {
				discard;
			}
		}
	}
#endif
	vec4 surface = layer_surface[layer];
	vec4 tint = layer_tint[layer];
	vec4 texel = texture(layers_tex, vec3(UV, float(layer)));
	vec3 albedo = texel.rgb * tint.rgb;
	float rough = surface.z;
	if (ground > 0.5) {
		// Large soft patches hide the repeat of the ground photo.
		float patches = value_noise(UV * 0.37) * 0.65 + value_noise(UV * 1.9 + 7.3) * 0.35;
		if (ground_mix > 0.0) {
			// And where the patches say so the same photo is read again, turned
			// and at another size: no crack comes back every few metres.
			vec3 other = texture(layers_tex, vec3(UV.yx * vec2(-0.61, 0.61) + vec2(0.37, 0.71), float(layer))).rgb * tint.rgb;
			albedo = mix(albedo, other, ground_mix * smoothstep(0.38, 0.62, value_noise(UV * 0.83 + 3.1)));
		}
		albedo *= 0.78 + 0.44 * patches;
	}
	if (tint.a > 2.5) {
		albedo = tint.rgb;
	} else if (tint.a > 1.5) {
		// Window glass without a texture: a dim room with a back wall
		// GLASS_ROOM_M behind the pane (it moves against the frame as the
		// camera moves), a curtain on some windows, dirt towards the bottom
		// edge, and the overcast sky in the pane: bright where it mirrors
		// the sky, darker where it mirrors the houses across the street.
		vec3 eye = normalize(pane_eye);
		vec2 behind = pane.xy - eye.xy / max(eye.z, 0.3) * GLASS_ROOM_M;
		vec2 cell = floor(pane.xy + 0.5);
		float pick = fract(sin(dot(cell + origin, vec2(12.9898, 78.233))) * 43758.5453);
		float x = abs(fract(behind.x + 0.5) - 0.5);
		float fold = 0.8 + 0.2 * sin(behind.x * 90.0);
		float drawn = pick > 0.55 ? smoothstep(0.10, 0.12, x) : (pick > 0.3 ? 1.0 : 0.0);
		// The back of the room: a paler wall with something dark standing on its floor.
		float back = 0.35 + 0.65 * smoothstep(0.2, 0.7, value_noise(behind * vec2(1.7, 1.1) + origin + cell));
		vec3 room = glass_room * (1.0 + 2.2 * back * step(0.3, fract(pick * 5.0)));
		vec3 inside = mix(room, glass_curtain * fold, drawn * 0.8);
		float grime = 0.35 * value_noise(pane.xy * vec2(7.0, 4.0) + origin);
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = pow(1.0 - facing, 3.0);
		// What the pane mirrors: up = sky, level = a broken skyline.
		float lift = -eye.y + 0.35 * eye.z;
		float skyline = 0.12 + 0.2 * value_noise(vec2(pane.x * 0.9 + eye.x * 3.0, cell.y) + origin);
		float sky = smoothstep(skyline - 0.06, skyline + 0.10, lift);
		albedo = mix(inside, vec3(0.30, 0.29, 0.26), grime) * tint.rgb;
		EMISSION = glass_sky * (0.07 + 0.25 * sky + 0.5 * fresnel) * (1.0 - grime) * mix(0.55, 1.0, sky);
		rough = mix(surface.z, 0.6, grime);
	} else if (detail_strength > 0.0 && surface.y > 0.5 && tint.a < 2.5) {
		// (Only layers laid out in metres: on a door or a leaf card, which
		// have their own UV, the fine read would show small copies of it.)
		// Close to the camera the same texture is read again, much finer, and
		// its light and dark are laid over the first: grain instead of blur.
		float near = 1.0 - smoothstep(DETAIL_NEAR_M, DETAIL_FAR_M, -VERTEX.z);
		if (near > 0.0) {
			float fine = texture(layers_tex, vec3(UV * DETAIL_SCALE + vec2(0.37, 0.61), float(layer))).g / max(layer_mean[layer], 0.02);
			albedo *= mix(1.0, clamp(fine, 0.6, 1.45), near * detail_strength);
		}
	}
	ALBEDO = albedo * COLOR.rgb;
	ROUGHNESS = rough;
	METALLIC = surface.w;
#ifdef RP_CUTOUT
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}
