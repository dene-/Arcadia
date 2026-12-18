shader_type canvas_item;

#include "res://game/world/region/effects/surface_detail.gdshaderinc"

void fragment() {
	COLOR.rgb = detail(COLOR.rgb);
}
