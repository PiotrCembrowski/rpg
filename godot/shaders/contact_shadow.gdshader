shader_type canvas_item;
render_mode blend_mul;
// Contact shadow under a baked-scene character (section 10.2): an ellipse that multiplies
// the background by `shade`, depth-tested like the sprite. Its pixels lie on the floor,
// so a pixel `row` rows below the top is at depth top_depth + 2·row (on a floor plane,
// one screen row down is two units of x + y).

uniform float shade = 0.6;
uniform sampler2D depth_crop : filter_nearest, repeat_disable;
uniform float top_depth = 0.0;
uniform bool depth_test = true;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) discard;
	if (depth_test) {
		vec2 rg = texture(depth_crop, UV).rg;
		float scene_d = floor(rg.g * 255.0 + 0.5) * 256.0 + floor(rg.r * 255.0 + 0.5);
		float row = floor(UV.y * float(textureSize(TEXTURE, 0).y));
		if (scene_d > top_depth + 2.0 * row + 2.0) discard;
	}
	float r = length((UV - vec2(0.5))*2.0);
	COLOR = vec4(vec3(mix(shade*0.68,1.0,smoothstep(0.08,1.0,r))), 1.0);
}
