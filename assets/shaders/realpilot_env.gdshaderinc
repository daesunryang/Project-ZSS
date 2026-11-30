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

const int MAX_LAYERS = 40;
const float FLAG_METRIC = 0.5;
const float FLAG_WORLD = 0.25;

uniform sampler2DArray layers_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// x: metres per repeat, y: 0 mesh UV / 1 box, z: roughness, w: metallic
uniform vec4 layer_surface[MAX_LAYERS];
// rgb: tint, a: 0 texture / 1 texture turned a quarter / 2 glass / 3 plain colour
uniform vec4 layer_tint[MAX_LAYERS];
uniform vec3 glass_sky : source_color = vec3(0.37, 0.42, 0.48);
uniform vec3 glass_room : source_color = vec3(0.035, 0.04, 0.045);
uniform vec3 glass_curtain : source_color = vec3(0.34, 0.33, 0.30);

varying flat int layer;
varying float ground;
varying vec3 pane;
varying flat vec2 origin;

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
	origin = floor(MODEL_MATRIX[3].xz);
	vec4 surface = layer_surface[layer];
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
		if (a.y >= a.x && a.y >= a.z) {
			// Tops and roof slopes: rows run along the ridge, V runs down the slope.
			float along_slope = 1.0 / max(a.y, 0.35);
			uv = a.x > a.z ? vec2(p.z, p.x * sign(n.x) * along_slope) : vec2(p.x, p.z * (n.z < 0.0 ? -1.0 : 1.0) * along_slope);
		} else if (a.x > a.z) {
			uv = vec2(p.z, -p.y);
		} else {
			uv = vec2(p.x, -p.y);
		}
		pane = vec3(uv, 0.0);
		UV = (layer_tint[layer].a > 0.5 && layer_tint[layer].a < 1.5 ? uv.yx : uv) / surface.x;
	}
}

void fragment() {
	vec4 surface = layer_surface[layer];
	vec4 tint = layer_tint[layer];
	vec4 texel = texture(layers_tex, vec3(UV, float(layer)));
	vec3 albedo = texel.rgb * tint.rgb;
	float rough = surface.z;
	if (ground > 0.5) {
		// Large soft patches hide the repeat of the ground photo. No second texture read.
		float patches = value_noise(UV * 0.37) * 0.65 + value_noise(UV * 1.9 + 7.3) * 0.35;
		albedo *= 0.78 + 0.44 * patches;
	}
	if (tint.a > 2.5) {
		albedo = tint.rgb;
	} else if (tint.a > 1.5) {
		// Window glass without a texture: a dim room, a curtain on some windows,
		// dirt towards the bottom edge and the overcast sky at grazing angles.
		vec2 cell = floor(pane.xy + 0.5);
		float pick = fract(sin(dot(cell + origin, vec2(12.9898, 78.233))) * 43758.5453);
		float x = abs(fract(pane.x + 0.5) - 0.5);
		float fold = 0.8 + 0.2 * sin(pane.x * 90.0);
		float drawn = pick > 0.55 ? smoothstep(0.10, 0.12, x) : (pick > 0.3 ? 1.0 : 0.0);
		vec3 inside = mix(glass_room, glass_curtain * fold, drawn * 0.8);
		float grime = 0.35 * value_noise(pane.xy * vec2(7.0, 4.0) + origin);
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		albedo = mix(inside, vec3(0.30, 0.29, 0.26), grime) * tint.rgb;
		EMISSION = glass_sky * (0.05 + 0.45 * fresnel) * (1.0 - grime);
		rough = mix(surface.z, 0.6, grime);
	}
	ALBEDO = albedo * COLOR.rgb;
	ROUGHNESS = rough;
	METALLIC = surface.w;
#ifdef RP_CUTOUT
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}
