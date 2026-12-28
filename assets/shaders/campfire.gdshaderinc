// One looping flipbook (8 x 8 pictures of 256 px) on a quad that turns to the
// camera about the vertical and leans halfway towards a camera looking down.
// explosion.gdshader uses the quad and the pictures too, without the loop.
// Picture layout and sampling are changed from the playback shader exported by Eteru-ThreeJS-VFX
// (SunneV, SPDX-License-Identifier: Apache-2.0, see CREDITS.md). The quad's origin is the foot of the
// picture; the instance has no rotation or scale (its size is fire_size).

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform float loop_sec = 5.0;
uniform float gain = 1.0;
// Seconds this fire is ahead of the others.
instance uniform float phase_sec = 0.0;
// How large this fire is: 1 = the quad as it is.
instance uniform float fire_size = 1.0;

const int FRAMES = 64;
const int COLUMNS = 8;
const float TILE_PX = 256.0;
const float LEAN = 0.5;
// The pictures touch the top of their tile: fade out before it.
const float TOP_FADE = 0.1;

vec3 facing_quad(vec3 foot, vec3 eye, vec3 eye_up, vec2 corner) {
	vec3 to_eye = eye - foot;
	vec3 right = normalize(vec3(to_eye.z, 0.0, -to_eye.x) + vec3(1e-5, 0.0, 0.0));
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), eye_up, LEAN));
	return foot + (right * corner.x + up * corner.y) * fire_size;
}

vec4 picture(int index, vec2 at) {
	vec2 px = vec2(float(index % COLUMNS), float(index / COLUMNS)) * TILE_PX + 2.5 + at * (TILE_PX - 5.0);
	return textureLod(atlas, px / (TILE_PX * float(COLUMNS)), 0.0);
}

// `cursor`: 0 to 64, the picture and how far it is on the way to the next one.
vec4 blended(vec2 at, float cursor) {
	int index = min(int(cursor), FRAMES - 1);
	vec4 now = picture(index, at);
	vec4 next = picture((index + 1) % FRAMES, at);
	float opacity = mix(now.a, next.a, fract(cursor));
	vec3 color = mix(now.rgb * now.a, next.rgb * next.a, fract(cursor)) / max(opacity, 1e-5);
	return vec4(color * gain, opacity * smoothstep(0.0, TOP_FADE, at.y));
}

vec4 flipbook(vec2 at, float seconds) {
	return blended(at, fract(seconds / loop_sec) * float(FRAMES));
}
