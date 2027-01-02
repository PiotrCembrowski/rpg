shader_type canvas_item;
#include "res://effects/divine/consecration.gdshaderinc"
void fragment() {
	COLOR=kindle(COLOR,UV/TEXTURE_PIXEL_SIZE,.5);
}
