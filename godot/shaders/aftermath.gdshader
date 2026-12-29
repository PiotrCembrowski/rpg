shader_type canvas_item;
// Bellhaven after the rescue. Preserve the street plan and leave smoke on the roofs.
void fragment(){
	vec3 c = texture(TEXTURE,UV).rgb;
	float smoke = smoothstep(0.07,0.43,c.r-c.b);
	float grey = dot(c,vec3(0.25,0.6,0.15));
	vec3 ash = vec3(0.61,0.69,0.72)*(grey*0.52+0.07);
	COLOR = vec4(mix(c*vec3(0.91,1.0,1.12),ash,smoke),1.);
}
