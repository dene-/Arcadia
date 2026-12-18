shader_type canvas_item;

#include "res://game/world/region/effects/foliage.gdshaderinc"

void fragment() {
	COLOR = foliage(COLOR);
}
