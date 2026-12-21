shader_type spatial;
render_mode cull_disabled;
// Every far generic zombie in one draw each (docs/09 §14.24). The mesh holds
// all parts of one sex: UV2.x is the part (FarZombieLook.PARTS), UV2.y the
// texture layer (tools/blender/build_far_people.py). One material is shared.

// Layers: skin, aged skin, jacket, pants, shoes, hair, beard, eye.
const int SKIN_AGED = 1;
const int JACKET = 2;
const int PANTS = 3;
const int HAIR = 5;
const int BEARD = 6;
// Then four wound layers for each pattern. -1 = the layer has no wounds.
const int WOUNDS_FROM = 8;
const int WOUNDS_PER_PATTERN = 4;
const int WOUND_OF[8] = {0, 0, 1, 2, 3, -1, -1, -1};
// Averages of the roughness and occlusion maps of the near model.
const float ROUGHNESS_OF[8] = {0.56, 0.56, 0.83, 0.83, 0.59, 0.66, 0.74, 0.10};
const float OCCLUSION_OF[8] = {0.99, 0.99, 0.82, 0.92, 0.82, 0.88, 0.88, 0.96};

uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;

// Bit n is set when part n is worn.
instance uniform int shown_parts = 0;
instance uniform int pattern = 0;
instance uniform vec4 skin_color : source_color = vec4(1.0);
instance uniform vec4 top_color : source_color = vec4(1.0);
instance uniform vec4 bottom_color : source_color = vec4(1.0);
instance uniform vec4 hair_color : source_color = vec4(1.0);
instance uniform vec4 beard_color : source_color = vec4(1.0);
// Shoes and eyes: white times the shade.
instance uniform vec4 plain_color : source_color = vec4(1.0);
instance uniform vec4 flash_color : source_color = vec4(0.0);

varying flat int layer;
varying flat vec3 tint;

void vertex() {
	// A part that is not worn becomes one point, in the shadows too.
	if (((shown_parts >> int(round(UV2.x))) & 1) == 0) {
		VERTEX = vec3(0.0);
	}
	layer = int(round(UV2.y));
	tint = plain_color.rgb;
	if (layer <= SKIN_AGED) {
		tint = skin_color.rgb;
	} else if (layer == JACKET) {
		tint = top_color.rgb;
	} else if (layer == PANTS) {
		tint = bottom_color.rgb;
	} else if (layer == HAIR) {
		tint = hair_color.rgb;
	} else if (layer == BEARD) {
		tint = beard_color.rgb;
	}
}

void fragment() {
	vec3 albedo = texture(layers, vec3(UV, float(layer))).rgb * tint;
	int wound = WOUND_OF[layer];
	// Its colour is already multiplied by its cover (alpha).
	vec4 wounds = texture(layers, vec3(UV, float(WOUNDS_FROM + pattern * WOUNDS_PER_PATTERN + max(wound, 0))));
	if (wound >= 0) {
		albedo = albedo * (1.0 - wounds.a) + wounds.rgb;
	}
	// The hit flash covers the lit surface, like the overlay of the near parts.
	float lit = 1.0 - flash_color.a;
	ALBEDO = albedo * lit;
	EMISSION = flash_color.rgb * flash_color.a;
	SPECULAR = 0.5 * lit;
	ROUGHNESS = ROUGHNESS_OF[layer];
	AO = OCCLUSION_OF[layer];
}
