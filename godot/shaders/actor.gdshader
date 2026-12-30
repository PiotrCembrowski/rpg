shader_type canvas_item;
// Actors: multiply tint, flash to a colour, and an optional per-pixel depth test
// against a baked scene (section 10.2). On the world map a hidden pixel becomes a dithered
// dark silhouette instead (silhouette_when_hidden), and wading cuts the bottom rows.

// Read the new art inside the original actor quad. The depth crop, wading,
// silhouette, interaction and visibility tests below all stay in simulation pixels.
uniform sampler2D walker : source_color, filter_linear, repeat_disable;
uniform bool undead = false;
uniform bool soaked = false;
uniform float stride = 0.0;
uniform bool citizen = false;
uniform float aspect = 1.0;
uniform bool knight = false;
uniform vec2 cell = vec2(0.0);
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
// World map: where the scene hides a sprite pixel, draw every other pixel in #0E0C10 at 70%.
uniform bool silhouette_when_hidden = false;
uniform vec4 silhouette_color : source_color = vec4(0.0549, 0.0471, 0.0627, 0.7);
// Sprite rows cut from the bottom (marsh wading).
uniform int wade_rows = 0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (undead) {
		vec2 foot = UV;
		float leg = smoothstep(0.55,0.94,UV.y);
		float side = smoothstep(0.45,0.55,UV.x)*2.0-1.0;
		foot.x += leg*side*stride*0.042;
		foot.y += leg*max(0.0,side*stride)*0.064;
		c = texture(TEXTURE,foot);
		c.rgb *= soaked ? vec3(1.0,1.58,1.86) : vec3(1.56,1.49,1.36);
	} else if (citizen) {
		vec2 local = (UV - vec2(0.5)) * vec2(min(1.0,aspect*1.1),1.04) + vec2(0.5,0.526);
		if (local.y >= 0.991) discard;
		c = texture(walker,(local+cell)*0.25);
		c.rgb *= 1.22;
	} else if (knight) {
		vec2 local = (UV - vec2(0.5)) * vec2(0.64,1.0) + vec2(0.5,0.512);
		if (local.y >= 0.995) discard;
		vec2 pos = (local + cell)*0.25;
		c = texture(walker,pos);
		float edge = max(0.0,c.a-texture(walker,pos-vec2(0.0035)).a);
		c.rgb = c.rgb * 1.25 + vec3(0.45,0.36,0.19)*edge;
	}
	float h = float(textureSize(TEXTURE, 0).y);
	float row = floor(UV.y * h);
	if (wade_rows > 0 && row >= h - float(wade_rows)) discard;
	bool hidden = false;
	if (depth_test) {
		vec2 duv = vec2(flip_h ? 1.0 - UV.x : UV.x, UV.y);
		vec2 rg = texture(depth_crop, duv).rg;
		vec2 b = depth_lo_hi ? rg.gr : rg.rg;
		float scene_d = floor(b.x * 255.0 + 0.5) * 256.0 + floor(b.y * 255.0 + 0.5);
		float sprite_d = feet_depth + (feet_row - row);   // higher = closer to the camera
		hidden = scene_d > sprite_d + 2.0;                // hidden behind the scene
	}
	if (hidden) {
		if (!silhouette_when_hidden || c.a < 0.5) discard;
		ivec2 px = ivec2(floor(FRAGCOORD.xy));
		if ((px.x + px.y) % 2 != 0) discard;
		COLOR = vec4(mix(silhouette_color.rgb, flash_color.rgb, flash), silhouette_color.a);
	} else {
		c.rgb = mix(c.rgb * (knight ? mix(tint.rgb,vec3(1.0),0.38) : tint.rgb), flash_color.rgb, flash);
		COLOR = vec4(c.rgb, c.a * tint.a);
	}
}
