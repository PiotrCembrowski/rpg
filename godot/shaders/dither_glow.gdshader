shader_type canvas_item;
render_mode blend_add;
// A radial or elliptic falloff, quantised with a 4×4 Bayer matrix in stage pixels.
// Draw it on a rect that covers the glow; `radius` is in stage pixels (x, y).

uniform vec2 center = vec2(0.0);
uniform vec2 radius = vec2(16.0, 16.0);
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float strength = 0.1;
uniform float steps = 4.0;
uniform float falloff_pow = 2.0;
// bands: full inside 0.45, half to 0.75, then a dithered half to the rim (flat-scene candle glow).
uniform bool bands = false;
// gain multiplies the falloff before quantising (battle glows: k·0.55; ground lights: k).
uniform float gain = 1.0;
// Bayer in stage pixels from the rect's local pixel + origin, instead of FRAGCOORD.
uniform bool bayer_local = false;
uniform vec2 bayer_origin = vec2(0.0);

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[y * 4 + x]) / 16.0;
}

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = floor(local_pos) + 0.5 - center;
	float d = length(p / radius);
	float q;
	if (bands) {
		if (d > 1.0) { q = 0.0; }
		else if (d < 0.45) { q = 1.0; }
		else if (d < 0.75) { q = 0.5; }
		else { q = bayer4(floor(local_pos)) < 1.0 - (d - 0.75) / 0.25 ? 0.5 : 0.0; }
	} else {
		float v = pow(max(0.0, 1.0 - d), falloff_pow) * gain;
		vec2 bp = bayer_local ? floor(local_pos) + bayer_origin : floor(FRAGCOORD.xy);
		q = floor(v * steps + bayer4(bp)) / steps;
	}
	COLOR = vec4(color.rgb * q * strength, 1.0);
}
