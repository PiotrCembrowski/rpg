shader_type canvas_item;
varying vec4 tint;
void vertex(){ tint = COLOR; }
void fragment(){
	vec4 ink = texture(TEXTURE,UV);
	float paper = min(ink.r,min(ink.g,ink.b));
	ink.a *= (1.-smoothstep(.76,.94,paper))*smoothstep(.76,.99,ink.a);
	COLOR = ink*tint;
}
