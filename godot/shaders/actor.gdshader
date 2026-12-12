shader_type canvas_item;
// Actors: multiply tint, flash to a colour, and an optional per-pixel depth test
// against a baked scene (section 10.2).

uniform vec4 tint : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform bool depth_test = false;
uniform sampler2D depth_crop : filter_nearest, repeat_disable;
uniform float feet_depth = 0.0;
uniform float feet_row = 0.0;
uniform bool flip_h = false;
// depth.bin is little-endian: a crop copied straight from it holds the low byte in R.
uniform bool depth_lo_hi = false;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (depth_test) {
		vec2 duv = vec2(flip_h ? 1.0 - UV.x : UV.x, UV.y);
		vec2 rg = texture(depth_crop, duv).rg;
		vec2 b = depth_lo_hi ? rg.gr : rg.rg;
		float scene_d = floor(b.x * 255.0 + 0.5) * 256.0 + floor(b.y * 255.0 + 0.5);
		float row = floor(UV.y * float(textureSize(TEXTURE, 0).y));
		float sprite_d = feet_depth + (feet_row - row);   // higher = closer to the camera
		if (scene_d > sprite_d + 2.0) discard;            // hidden behind the scene
	}
	c.rgb = mix(c.rgb * tint.rgb, flash_color.rgb, flash);
	COLOR = vec4(c.rgb, c.a * tint.a);
}
