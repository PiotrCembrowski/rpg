shader_type canvas_item;
// Reconstruct the visible point from the same x+y+z field used by the actors.
// A vertical wall loses a unit of depth per row. A level floor gains two.
uniform sampler2D relief : filter_nearest, repeat_disable;
uniform sampler2D material_sheet : source_color, filter_linear_mipmap;
uniform vec2 projection;
uniform vec2 corner;
uniform float strength : hint_range(0,1.5) = 0.94;
uniform bool street;

float distance_at(vec2 uv) {
	vec2 pair = floor(texture(relief,uv).rg*255.0+0.5);
	return pair.x + 256.0*pair.y;
}

void fragment() {
	vec4 art = texture(TEXTURE,UV);
	vec2 pixel = UV/TEXTURE_PIXEL_SIZE + corner;
	vec2 d = pixel - projection;
	float depth = distance_at(UV);
	float z = (depth - 2.0*d.y)/3.0;
	vec2 floor_xy = vec2(d.x + depth-z, depth-z-d.x)*0.5;
	float dy = (distance_at(UV+vec2(0.,TEXTURE_PIXEL_SIZE.y*2.))-distance_at(UV-vec2(0.,TEXTURE_PIXEL_SIZE.y*2.)))*0.25;
	float dx = (distance_at(UV+vec2(TEXTURE_PIXEL_SIZE.x*2.,0.))-distance_at(UV-vec2(TEXTURE_PIXEL_SIZE.x*2.,0.)))*0.25;
	float wall = 1.0-smoothstep(0.1,0.65,abs(dy+1.0));
	float vegetation = smoothstep(0.0,0.04,art.g-art.r)*float(street);
	float roof = smoothstep(145.0,185.0,z)*(1.0-wall);
	vec2 surface = mix(floor_xy,vec2(d.x,-z),wall);
	vec2 tile = vec2(max(roof,wall),max(wall,vegetation));
	vec2 coord = (fract(surface/196.0)*0.99+0.005+step(vec2(0.5),tile))*0.5;
	float grain = textureLod(material_sheet,coord,1.7).r;
	float lit = smoothstep(0.28,0.75,art.r);
	float ao = clamp((abs(dx)-1.0)*0.014 + abs(dy-clamp(dy,-1.0,2.0))*0.03,0.,0.32);
	vec3 result = art.rgb * (1.0-ao);
	result *= 1.0 + (grain-0.44)*strength*(street?1.32:0.80);
	if(street){
		result *= mix(vec3(0.79,0.88,0.94),vec3(1.0,0.87,0.69),lit);
		result += max(grain-0.53,0.)*vec3(0.10,0.14,0.16)*(1.0-wall);
	}
	COLOR = vec4(result,art.a);
}
