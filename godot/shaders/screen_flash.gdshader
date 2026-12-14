shader_type canvas_item;
// The battle's screen flash (5_battle.md §5, layer 10): a radial gaussian glow that
// brightens what is under it: rgb × (1 + f) + f × 36/255, f = exp(−((x−cx)/rx)² − ((y−cy)/ry)²) × strength.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 center = vec2(320.0, 180.0);
uniform vec2 radius = vec2(120.0, 90.0);
uniform float strength = 0.0;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = (floor(local_pos) - center) / radius;
	float f = exp(-dot(p, p)) * strength;
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	COLOR = vec4(c * (1.0 + f) + f * 36.0 / 255.0, 1.0);
}
