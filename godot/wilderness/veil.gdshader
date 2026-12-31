shader_type canvas_item;
uniform float amount;
uniform float motion;
void fragment() {
	vec2 p = (UV-0.5)*2.0;
	float edge = smoothstep(0.33,1.26,length(p));
	float shadow = sin(17.0*p.x+2.0*p.y+sin(p.y*6.0)+amount*motion*2.0);
	COLOR = vec4(0.017,0.023,0.047,amount*edge*(0.66+0.10*shadow));
}
