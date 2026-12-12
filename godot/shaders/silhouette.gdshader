shader_type canvas_item;
// Fills opaque pixels with one colour and alpha (afterimages, hit flashes).

uniform vec4 fill : source_color = vec4(1.0);

void fragment() {
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(fill.rgb, step(0.5, a) * fill.a);
}
