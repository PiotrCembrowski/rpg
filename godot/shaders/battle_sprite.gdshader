shader_type canvas_item;
#include "res://effects/divine/consecration.gdshaderinc"
// Battle combatants (5_battle.md §5): a flash to a colour (white silhouette on a hit,
// gold-white for holy hits on the undead, a cold tint on heroes hit by the wraith) and the
// Bayer-threshold death dissolve (mode 0: darkest pixels first; mode 1: from the bottom row up).
// flash_dither: the flash covers a Bayer share of the pixels (`flash` of them) at full colour
// instead of mixing every pixel (the Thief's Lantern Flash: hard frames, never a smooth fade).

uniform vec2 vertical_uv = vec2(0.0, 1.0);
uniform bool spectral = false;
uniform float reflected_light = 0.0;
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
	c.a = COLOR.a; // Preserve the per-actor blend into the articulated reaction.
	float v = (UV.y - vertical_uv.x) / vertical_uv.y;
	vec2 step_uv = TEXTURE_PIXEL_SIZE * 2.2;
	float edge = max(0.0, c.a - texture(TEXTURE, UV - step_uv).a);
	c.rgb *= 1.12 - 0.22 * smoothstep(0.68,1.0,v);
	c.rgb += edge * (spectral ? vec3(0.18,0.62,0.52) : vec3(0.38,0.29,0.16));
	// Pick out the existing bright metal and silhouette facing the light.
	float sheen = smoothstep(.28,.83,max(c.r,max(c.g,c.b)));
	c.rgb += vec3(1.,.73,.34)*reflected_light*(.07+.32*edge+.41*sheen);
	if (spectral) c.rgb += vec3(0.01,0.095,0.09) * v;
	if (dissolve > 0.0) {
		vec2 px = floor(UV * vec2(textureSize(TEXTURE, 0)));
		float key = dissolve_mode == 0 ? dot(c.rgb, vec3(0.299, 0.587, 0.114)) : 1.0 - v;
		if (key * 0.85 + bayer4(px) * 0.15 < dissolve * 1.0001) discard;
	}
	if (flash_dither) {
		vec2 fp = floor(UV * vec2(textureSize(TEXTURE, 0)));
		COLOR = vec4(bayer4(fp) < flash ? flash_color.rgb : c.rgb, c.a);
	} else {
		COLOR = vec4(mix(c.rgb, flash_color.rgb, flash), c.a);
	}
	COLOR = kindle(COLOR,UV/TEXTURE_PIXEL_SIZE,v);
}
