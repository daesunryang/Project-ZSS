shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, skip_vertex_transform;
// The smoke of a campfire: lit from every side alike, by the sky, the sun and
// the fire below it, so it never glows in the dark.
#include "campfire.gdshaderinc"

// How much of the light of the fire the smoke takes: more turns it brown to the top.
const float FIRE_SHARE = 0.16;

void vertex() {
	VERTEX = (VIEW_MATRIX * vec4(facing_quad(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[1].xyz, VERTEX.xy), 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec4 smoke = flipbook(UV, TIME + phase_sec);
	ALBEDO = smoke.rgb;
	ALPHA = smoke.a;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.5 : FIRE_SHARE) * ATTENUATION * LIGHT_COLOR / PI;
}
