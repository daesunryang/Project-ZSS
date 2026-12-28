shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, skip_vertex_transform;
// One explosion, played once: what is bright in the picture shines by itself,
// the smoke and the dust are lit from every side alike.
#include "campfire.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// The picture this explosion is at, 0 to 63.
instance uniform float cursor = 0.0;

// It fades over this much before the ground or a wall, instead of being cut by it.
const float SOFT_M = 2.0;
// How bright (linear) a colour of the picture is when it begins to shine, and when it only shines.
const float GLOW_FROM = 0.6;
const float GLOW_FULL = 1.1;
// The faintest parts of the compressed picture are blocks: leave them out.
const float FAINT = 0.05;
// The first pictures are cream: bring their colour to that of the later fire, all of it until picture
// FIRST_FULL (0.16 s) and none from FIRST_END (0.38 s). The whitest part, the core, stays bright.
const float FIRST_FULL = 6.0;
const float FIRST_END = 12.0;
const vec2 FIRE_HUE = vec2(0.43, 0.12);
const float KEEP = 0.22;
// It is also less bright, or the screen would turn it cream again; that goes first (DIM_FULL to DIM_END).
const float FIRST_DIM = 0.68;
const float DIM_FULL = 2.0;
const float DIM_END = 9.0;

vec3 first_moment(vec3 color, float at) {
	float most = max(color.r, max(color.g, color.b));
	vec2 hue = color.gb / max(most, 1e-5);
	float core = smoothstep(0.45, 0.95, hue.y);
	vec2 warm = min(hue, FIRE_HUE + (hue - FIRE_HUE) * KEEP) * (1.0 + vec2(0.4, 0.3) * core);
	float bright = mix(FIRST_DIM, 1.0, max(core, smoothstep(DIM_FULL, DIM_END, at)));
	vec3 changed = most * bright * vec3(1.0, warm);
	return mix(color, changed, 1.0 - smoothstep(FIRST_FULL, FIRST_END, at));
}

void vertex() {
	VERTEX = (VIEW_MATRIX * vec4(facing_quad(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[1].xyz, VERTEX.xy), 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec4 blast = blended(UV, cursor);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float glow = smoothstep(GLOW_FROM, GLOW_FULL, max(blast.r, max(blast.g, blast.b)));
	blast.rgb = mix(blast.rgb, first_moment(blast.rgb, cursor), glow);
	ALBEDO = blast.rgb * (1.0 - glow);
	EMISSION = blast.rgb * glow;
	ALPHA = max(blast.a - FAINT, 0.0) / (1.0 - FAINT) * smoothstep(0.0, SOFT_M, VERTEX.z - behind.z / behind.w);
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.5 : 0.1) * ATTENUATION * LIGHT_COLOR / PI;
}
