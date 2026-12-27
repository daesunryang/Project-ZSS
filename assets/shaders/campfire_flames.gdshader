shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// The flames of a campfire: they shine by themselves.
#include "campfire.gdshaderinc"

void vertex() {
	VERTEX = (VIEW_MATRIX * vec4(facing_quad(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX[1].xyz, VERTEX.xy), 1.0)).xyz;
}

void fragment() {
	vec4 fire = flipbook(UV, TIME + phase_sec);
	ALBEDO = fire.rgb;
	ALPHA = fire.a;
}
