shader_type canvas_item;
// Battle combatants (5_battle.md §5): a flash to a colour (white silhouette on a hit,
// gold-white for holy hits on the undead, a cold tint on heroes hit by the wraith) and the
// Bayer-threshold death dissolve (mode 0: darkest pixels first; mode 1: from the bottom row up).
// flash_dither: the flash covers a Bayer share of the pixels (`flash` of them) at full colour
// instead of mixing every pixel (the Thief's Lantern Flash: hard frames, never a smooth fade).

uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform float dissolve = 0.0;
uniform int dissolve_mode = 0;
uniform bool flash_dither = false;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return float(m[y * 4 + x]) / 16.0;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (dissolve > 0.0) {
		vec2 px = floor(UV * vec2(textureSize(TEXTURE, 0)));
		float key = dissolve_mode == 0 ? dot(c.rgb, vec3(0.299, 0.587, 0.114)) : 1.0 - UV.y;
		if (key * 0.85 + bayer4(px) * 0.15 < dissolve * 1.0001) discard;
	}
	if (flash_dither) {
		vec2 fp = floor(UV * vec2(textureSize(TEXTURE, 0)));
		COLOR = vec4(bayer4(fp) < flash ? flash_color.rgb : c.rgb, c.a);
	} else {
		COLOR = vec4(mix(c.rgb, flash_color.rgb, flash), c.a);
	}
}
