shader_type canvas_item;
#include "res://effects/divine/noise.gdshaderinc"
uniform float clock;
uniform vec4 gold : source_color;
uniform vec4 core : source_color;
uniform vec4 amber : source_color;
uniform bool fine;
varying float seed;
varying float power;
void vertex() {
	power=COLOR.a;
	seed=COLOR.r*18.;
}
void fragment() {
	vec2 uv=UV;
	vec2 flow=vec2(uv.x*3.6+seed,uv.y*2.7+clock*3.6);
	float billow=silk(flow);
	float wisp=silk(flow*1.92+billow);
	float x=uv.x-.5+(.7-uv.y*.6)*(billow-.5);
	float flame=uv.y*.77-abs(x)*1.62+.37*wisp+.30*billow;
	if (fine) flame+=.11*(silk(flow*4.2+wisp)-.5);
	float alpha=smoothstep(.39,.58,flame)*smoothstep(0.,.24,uv.y)*(1.-smoothstep(.75,1.,uv.y));
	alpha*=smoothstep(0.,.16,uv.x)*(1.-smoothstep(.84,1.,uv.x));
	vec3 light=mix(amber.rgb,gold.rgb,smoothstep(.46,.79,flame));
	COLOR=vec4(mix(light,core.rgb,smoothstep(.7,.95,flame)),alpha*power*.78);
}
