shader_type canvas_item;
// Bayer-threshold death dissolve. mode 0 = darkest pixels first, mode 1 = from the bottom row up.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int mode = 0;
uniform vec4 tint : source_color = vec4(1.0);

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[y * 4 + x]) / 16.0;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = floor(UV * vec2(textureSize(TEXTURE, 0)));
	float key;
	if (mode == 0) {
		key = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	} else {
		key = 1.0 - UV.y;
	}
	float t = key * 0.85 + bayer4(px) * 0.15;
	if (t < progress) discard;
	COLOR = vec4(c.rgb * tint.rgb, c.a * tint.a);
}
