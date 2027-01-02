shader_type canvas_item;
uniform float weight;
void fragment() {
	vec2 d = abs(UV - 0.5)*2.;
	float border = smoothstep(0.52,1.35,length(d));
	COLOR = vec4(0.21,0.009,0.025,border*weight);
}
