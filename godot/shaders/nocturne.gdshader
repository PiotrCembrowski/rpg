shader_type canvas_item;
render_mode unshaded;
// One pass on the stage texture. ColorRect menus and the HUD live outside it.
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform vec3 mist_color : source_color = vec3(0.52,0.65,0.68);
uniform float fog : hint_range(0,0.5) = 0.18;
uniform float edge : hint_range(0,0.8) = 0.37;
uniform float bloom : hint_range(0,1) = 0.32;
uniform float rays : hint_range(0,0.3) = 0.08;
uniform vec2 origin;
uniform float clock;
uniform bool enhanced = true;
uniform float patina = 0.0;
uniform float motion = 1.0;
varying vec4 tint;

void vertex() { tint = COLOR; }

void fragment() {
	vec3 base = texture(TEXTURE,UV).rgb;
	float light = dot(base,vec3(0.25,0.65,0.1));
	vec2 p = UV - 0.5;
	vec2 world = UV + origin;
	vec3 c = mix(base,vec3(light),0.065+0.22*patina);
	c *= mix(vec3(0.89,1.01,1.08), vec3(1.09,1.01,0.92),smoothstep(0.1,0.65,light));
	c += vec3(0.005,0.012,0.016)*(1.0-light);
	if (enhanced) {
		// Near wisps and more distant drifting banks at different parallaxes.
		vec2 wind = vec2(clock*0.014,clock*0.003);
		float low = texture(clouds,(UV+origin*0.77)*vec2(1.1,1.8)+wind).r;
		float near = texture(clouds,(UV+origin*1.12)*vec2(1.6,3.8)-wind*1.6).r;
		float h = (p.y-0.18)*3.9 + (low-0.5)*1.3;
		float veil = smoothstep(0.34,0.84,0.55*low+0.45*near)/(1.0+h*h);
		c = mix(c,mist_color,veil*fog);
		float beam = texture(clouds,vec2(world.x*3.0+UV.y*0.94+wind.x*0.12,wind.y)).r;
		c += mist_color*rays*smoothstep(0.53,0.86,beam)*(1.0-UV.y);
		// A sparse cross of taps for small highlights. Only emissive pixels spill.
		vec2 dx = vec2(0.0026,0.0046);
		vec3 b = texture(TEXTURE,UV+dx).rgb + texture(TEXTURE,UV-dx).rgb;
		b += texture(TEXTURE,UV+vec2(dx.x,-dx.y)).rgb+texture(TEXTURE,UV-vec2(dx.x,-dx.y)).rgb;
		float warmth = smoothstep(0.07,0.42,base.r-base.b);
		float flame = (sin(10.3*clock+world.x*11.) + sin(16.1*clock+world.y*16.))*0.038*motion;
		c += bloom*max(b*0.25-0.48,vec3(0.0)) + base*warmth*flame;
		c *= 1.0 + patina*0.21*(low-0.5);
	}
	c *= 1.0 - edge*smoothstep(0.10,0.52,dot(p,p));
	COLOR = vec4(c,1.0)*tint;
}
