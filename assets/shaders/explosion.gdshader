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

void vertex() {
	VERTEX = (VIEW_MATRIX * vec4(facing_quad(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[1].xyz, VERTEX.xy), 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec4 blast = blended(UV, cursor);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float glow = smoothstep(GLOW_FROM, GLOW_FULL, max(blast.r, max(blast.g, blast.b)));
	ALBEDO = blast.rgb * (1.0 - glow);
	EMISSION = blast.rgb * glow;
	ALPHA = max(blast.a - FAINT, 0.0) / (1.0 - FAINT) * smoothstep(0.0, SOFT_M, VERTEX.z - behind.z / behind.w);
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.5 : 0.1) * ATTENUATION * LIGHT_COLOR / PI;
}
