shader_type canvas_item;
#include "res://effects/divine/consecration.gdshaderinc"
uniform vec2 point;
uniform vec2 direction;
uniform vec4 hue : source_color;
uniform float strength;
uniform float rim;
uniform float radius;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
}

void fragment() {
	if (strength > 0.001 && COLOR.a > 0.01) {
		vec2 d = world - point;
		float glow = 1.0 - smoothstep(0.,radius,length(d) + dot(d,direction)*0.28);
		vec2 px = TEXTURE_PIXEL_SIZE*2.;
		float edge = min(min(texture(TEXTURE,UV+vec2(px.x,0.)).a, texture(TEXTURE,UV-vec2(px.x,0.)).a),
			min(texture(TEXTURE,UV+vec2(0.,px.y)).a,texture(TEXTURE,UV-vec2(0.,px.y)).a));
		COLOR.rgb += hue.rgb * strength * (glow + rim*(1.-edge));
	}
	COLOR = kindle(COLOR,UV/TEXTURE_PIXEL_SIZE,.5);
}
