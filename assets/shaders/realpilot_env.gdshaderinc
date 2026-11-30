// Shared body of the step 2 environment pilot surfaces (branch art-real-env).
// Pieces are drawn stretched (a 1 m facade scaled to the wall run, a unit roof
// scaled to the house), so tiling textures are projected in local metres after
// the instance scale instead of using mesh UVs.
//   mapping 0: mesh UV            1: box projection, local metres (per vertex)
//           2: triplanar, local metres (per pixel)   3: world XZ (ground)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 metres_per_repeat = vec2(2.0, 2.0);
uniform int mapping = 1;
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float surface_metallic : hint_range(0.0, 1.0) = 0.0;
// Mixes in a much larger copy of the texture so big ground areas do not show the repeat.
uniform float macro_variation : hint_range(0.0, 1.0) = 0.0;

varying vec3 local_m;
varying vec3 local_n;

void vertex() {
	if (mapping == 1 || mapping == 2) {
		vec3 scale = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(0.0001));
		vec3 p = VERTEX * scale;
		vec3 n = normalize(NORMAL / scale);
		local_m = p;
		local_n = n;
		if (mapping == 1) {
			vec3 a = abs(n);
			vec2 uv;
			if (a.y >= a.x && a.y >= a.z) {
				// Tops and roof slopes: rows run along the ridge, V runs down the slope.
				float along_slope = 1.0 / max(a.y, 0.35);
				if (a.x > a.z) {
					uv = vec2(p.z, p.x * sign(n.x) * along_slope);
					TANGENT = vec3(0.0, 0.0, 1.0);
					BINORMAL = vec3(-sign(n.x), 0.0, 0.0);
				} else {
					uv = vec2(p.x, p.z * (n.z < 0.0 ? -1.0 : 1.0) * along_slope);
					TANGENT = vec3(1.0, 0.0, 0.0);
					BINORMAL = vec3(0.0, 0.0, n.z < 0.0 ? 1.0 : -1.0);
				}
			} else if (a.x > a.z) {
				uv = vec2(p.z, -p.y);
				TANGENT = vec3(0.0, 0.0, 1.0);
				BINORMAL = vec3(0.0, 1.0, 0.0);
			} else {
				uv = vec2(p.x, -p.y);
				TANGENT = vec3(1.0, 0.0, 0.0);
				BINORMAL = vec3(0.0, 1.0, 0.0);
			}
			UV = uv / metres_per_repeat;
		}
	} else if (mapping == 3) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		UV = world.xz / metres_per_repeat;
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 0.0, -1.0);
	}
}

void fragment() {
	vec4 texel;
	if (mapping == 2) {
		vec3 weight = pow(abs(normalize(local_n)), vec3(4.0));
		weight /= weight.x + weight.y + weight.z;
		texel = texture(albedo_tex, local_m.zy / metres_per_repeat) * weight.x
			+ texture(albedo_tex, local_m.xz / metres_per_repeat) * weight.y
			+ texture(albedo_tex, local_m.xy / metres_per_repeat) * weight.z;
	} else {
		texel = texture(albedo_tex, UV);
		if (use_normal && mapping != 0) {
			NORMAL_MAP = texture(normal_tex, UV).rgb;
			NORMAL_MAP_DEPTH = normal_strength;
		}
	}
	if (macro_variation > 0.0) {
		float macro = texture(albedo_tex, UV * 0.137 + vec2(0.31, 0.17)).g;
		texel.rgb *= mix(1.0, 0.55 + macro * 1.5, macro_variation);
	}
	ALBEDO = texel.rgb * tint.rgb * COLOR.rgb;
	ROUGHNESS = surface_roughness;
	METALLIC = surface_metallic;
#ifdef RP_CUTOUT
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}
