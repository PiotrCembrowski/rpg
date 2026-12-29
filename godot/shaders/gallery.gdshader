shader_type canvas_item;
// Architectural faces projected onto the generated manor diamond.
uniform sampler2D masonry : source_color, filter_linear_mipmap;
uniform sampler2D relief : source_color, filter_linear_mipmap;
uniform sampler2D distance_view : source_color, filter_linear;
uniform vec2 origin;
uniform vec2 plinth;
uniform float span;
uniform float height;
uniform vec2 left;
uniform vec2 right;
uniform bool outside;
uniform vec3 lantern : source_color = vec3(1.0,0.67,0.32);

void fragment(){
	vec2 pt = UV/TEXTURE_PIXEL_SIZE-origin;
	float x = abs(pt.x);
	float y = pt.y - x*0.5;
	vec4 source = texture(TEXTURE,UV);
	// The room description marker is now a separate sorted lectern.
	vec2 book = abs(UV/TEXTURE_PIXEL_SIZE - plinth + vec2(0.,10.));
	if (book.x <= 8. && book.y <= 12.) source = texture(TEXTURE,UV+vec2(16.,0.)*TEXTURE_PIXEL_SIZE);
	vec3 color = source.rgb;
	if(x < span && y >= 0.0 && pt.y + x*0.5 < span){
		vec2 floor_uv = vec2(pt.y + pt.x*0.5,pt.y - pt.x*0.5);
		vec2 tile = fract(floor_uv/144.0)*0.492+vec2(0.004,outside ? 0.504 : 0.004);
		float grain = textureLod(masonry,tile,1.3).r;
		float pool = exp(-distance(pt*vec2(1.,1.6),vec2(-62.,126.))*0.014);
		float contact = smoothstep(0.,16.,y);
		vec3 light = vec3(0.76,0.91,1.0)*0.76 + lantern*pool*1.35;
		color = (source.rgb*0.54 + vec3(grain)*0.46)*light*mix(0.52,1.,contact);
		if(source.r>0.34) color = source.rgb*vec3(1.35,1.11,0.76);
	} else if (!outside && x<span && y<0. && y>-height) {
		vec2 face = pt.x < 0. ? left : right;
		vec2 coord = vec2(fract(x/(span*0.5)),1.+y/height);
		vec3 albedo = textureLod(relief,face*0.5+coord*0.49+0.005,1.3).rgb;
		color = albedo * (0.66+0.32*sin(coord.y*3.14));
	} else {
		float fade = smoothstep(0.,40.,max(x-span,max(-y-(outside?0.:height),pt.y+x*0.5-span)));
		// Keep the distant architecture outside the playable diamond.
		vec2 view_uv = (UV-vec2(0.5,0.46))*vec2(1.34,1.4) + vec2(0.5);
		vec2 edge = abs(view_uv-0.5);
		float frame = 1.0-smoothstep(0.36,0.5,max(edge.x,edge.y));
		color = texture(distance_view,view_uv).rgb * vec3(0.35,0.46,0.57)*(0.12+0.68*fade)*frame;
	}
	COLOR = vec4(color,1.);
}
