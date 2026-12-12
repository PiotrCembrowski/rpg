shader_type canvas_item;
// Darkens everything except a soft circle (2 dithered steps at the edge).

uniform vec2 center = vec2(320.0, 180.0);
uniform float radius = 40.0;
uniform float darkness = 0.7;
uniform float amount : hint_range(0.0, 1.0) = 1.0;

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
	vec2 p = floor(local_pos) + 0.5;
	float d = length(p - center) / radius;
	float a;
	if (d < 1.0) { a = 0.0; }
	else if (d < 1.35) { a = bayer4(floor(local_pos)) < 0.5 ? darkness * 0.5 : 0.0; }
	else if (d < 1.7) { a = bayer4(floor(local_pos)) < 0.5 ? darkness : darkness * 0.5; }
	else { a = darkness; }
	COLOR = vec4(0.0, 0.0, 0.0, a * amount);
}
