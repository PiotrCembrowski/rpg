shader_type canvas_item;
render_mode unshaded;
uniform float wind;
uniform float rim;
uniform float flash;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// Both directional sheets use four columns and four rows. Ripple just
	// the sides of the lower cloak, leaving the feet and torso planted.
	vec2 cell = fract(UV*4.);
	float edge = smoothstep(.06,.22,abs(cell.x-.5));
	float cloth = edge*smoothstep(.35,.68,cell.y)*(1.-smoothstep(.72,.9,cell.y));
	vec2 uv = UV + vec2(.0035*sin(wind*4.+cell.y*11.)*cloth,0.);
	vec4 figure = texture(TEXTURE,uv);
	vec2 d = vec2(.009,.006);
	float border = max(texture(TEXTURE,uv+d).a,texture(TEXTURE,uv-d).a);
	float outline = clamp(border-figure.a,0.,1.)*rim;
	vec3 steel = mix(figure.rgb*tint.rgb,vec3(1.),flash);
	COLOR = vec4(mix(steel,vec3(1.,.79,.39),outline),max(figure.a,outline)*tint.a);
}
