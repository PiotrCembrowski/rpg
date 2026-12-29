shader_type canvas_item;
// A prop's existing alpha and sort position act as a window into the painting.
// The mask UV stays local even when a scripted prop moves.
uniform sampler2D plate : source_color, filter_linear;
uniform vec2 corner;
uniform vec2 extent;
void fragment() {
	vec2 pos = corner + UV / TEXTURE_PIXEL_SIZE;
	vec3 color = texture(plate,pos/extent).rgb;
	COLOR = vec4(color, texture(TEXTURE,UV).a);
}
