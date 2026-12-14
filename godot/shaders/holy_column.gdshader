shader_type canvas_item;
render_mode blend_add;
// Malachai's holy column (5_battle.md §5): a thin warm column of light, Bayer-dithered,
// brightest at its core and toward the ground, falling from the top of the stage onto the
// target. Pale gold and ivory, never fire.

uniform vec4 color : source_color = vec4(0.91, 0.72, 0.38, 1.0);
uniform float fall = 0.0;   // 0..1: how far down the column reaches
uniform float k = 1.0;      // brightness
uniform vec2 origin = vec2(0.0);

varying vec2 local_pos;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[y * 4 + x]) / 16.0;
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 px = floor(local_pos);
	float x = abs(UV.x - 0.5) * 2.0;                  // 0 at the core, 1 at the edge
	float core = pow(max(0.0, 1.0 - x), 2.0);
	float front = fall - UV.y;                         // only above the falling front
	float reach = front < 0.0 ? 0.0 : (front < 0.04 ? 1.4 : 1.0);
	float down = 0.35 + 0.65 * UV.y;                   // stronger near the ground
	float v = core * reach * down * k * 1.1;
	float q = floor(v * 4.0 + bayer4(px + origin)) / 4.0;
	COLOR = vec4(color.rgb * q, 1.0);
}
