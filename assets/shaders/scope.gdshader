shader_type canvas_item;
// What is seen through a scope (ScopeView, docs/11 §2.30): a round picture,
// black around it, a duplex reticle in it. Drawn on a rectangle over the screen.

uniform float radius = 0.44; // of the height of the screen
uniform float thin_px = 0.7;
uniform float thick_px = 2.6;

void fragment() {
	vec2 at = (UV - 0.5) / SCREEN_PIXEL_SIZE;
	float height = 1.0 / SCREEN_PIXEL_SIZE.y;
	float away = length(at) / height;
	float dark = smoothstep(radius * 0.99, radius, away);
	// The rim of the glass is dim.
	dark = max(dark, 0.75 * smoothstep(radius * 0.86, radius, away));
	float scale = height / 720.0;
	float across = min(abs(at.x), abs(at.y));
	float half_width = away > radius * 0.45 ? thick_px : thin_px;
	float line = 1.0 - smoothstep(half_width * scale, half_width * scale + 0.8, across);
	COLOR = vec4(0.0, 0.0, 0.0, max(dark, line * 0.95));
}
