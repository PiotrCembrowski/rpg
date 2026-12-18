shader_type canvas_item;
// A screen tint on every other stage pixel (the encounter flash), scaled by `amount`.

uniform vec4 color : source_color = vec4(0.85, 0.24, 0.2, 0.55);
uniform float amount = 0.0;

void fragment() {
	ivec2 p = ivec2(floor(FRAGCOORD.xy));
	if (amount <= 0.0 || (p.x + p.y) % 2 != 0) discard;
	COLOR = vec4(color.rgb, color.a * amount);
}
