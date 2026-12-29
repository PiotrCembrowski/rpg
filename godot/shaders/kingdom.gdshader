shader_type canvas_item;
render_mode unshaded;
uniform sampler2D kingdom : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D survey : filter_linear, repeat_disable;
uniform sampler2D roads : filter_linear_mipmap, repeat_disable;
uniform bool show_roads;
uniform sampler2D fx_tex : filter_nearest;
uniform vec2 chunk_origin;
uniform vec2 extent;
uniform float wind_strength;
uniform vec2 wind_dir;
uniform float motion_level;
uniform float t;
uniform bool fx_water = true;
uniform bool fx_trees = true;
uniform bool fx_grass = true;
uniform bool show_classes;
uniform bool rich = true;
uniform float daylight = 0.0;

void fragment() {
	vec2 p = (chunk_origin + UV * extent) / vec2(3840.,2160.);
	vec2 uv = p + (texture(survey,(p*vec2(224.,126.)+0.5)/vec2(225.,127.)).rg-0.5)*128./vec2(1120.,630.);
	vec3 mask = texture(fx_tex,UV).rgb;
	int region = int(round(mask.r*255.));
	float glint = 0.;
	if (rich && motion_level > 0.) {
		vec2 wind = p*vec2(138.,75.);
		float gust = sin(wind.x + t*0.85 + sin(wind.y - t*0.55));
		if (fx_water && region >= 3 && region <= 6) {
			float swell = sin(uv.y*970.+t*1.7+gust*1.4);
			uv.x += 0.00095*swell*motion_level;
			glint = max(0.,swell-0.52)*max(0.,gust)*0.46*motion_level;
		} else if ((fx_trees && region == 2) || (fx_grass && (region == 1 || region == 10))) {
			uv += wind_dir*wind_strength*0.00057*gust*motion_level;
		}
	}
	vec3 c = texture(kingdom,uv).rgb;
	if (show_roads) {
		float trail = textureLod(roads,p,1.55).r;
		float grain = fract(52.982 * fract(dot(floor(p*vec2(3840.,2160.)), vec2(.06711,.005837))));
		vec3 earth = vec3(.32,.255,.18) + grain*.072 + c*.45;
		c = mix(c,earth,trail*trail*.52*(1.-smoothstep(.20,.47,c.r)));
	}
	c += glint*vec3(0.47,0.75,1.);
	c *= vec3(1.,1.,1.) + daylight*vec3(0.19,0.115,0.02);
	if (rich) {
		// A distant cloud-bank over the marsh lights up briefly in a long cycle.
		float storm = max(0.,1.-abs(mod(t+8.,47.)-33.)*5.);
		c += vec3(.06,.085,.12)*storm*motion_level*smoothstep(.66,.95,p.x)*smoothstep(.42,.85,p.y);
		float clouds = sin(p.x*21.+t*0.09+sin(p.y*27.+t*0.067));
		c *= 1.+0.065*motion_level*clouds;
		c += c * smoothstep(0.22,0.6,c.r-c.b)*0.12*sin(7.*t+p.x*420.)*motion_level;
	}
	if (show_classes) c = mix(c,vec3(mask.r*20.,mask.gb),0.7);
	COLOR = vec4(c,1.);
}
