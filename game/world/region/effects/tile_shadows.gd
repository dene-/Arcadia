extends Node2D

## Each layer contributes one draw list to the sun mask. Project from the prop
## footprint, including any sub-cell offset stored on its tile alternative.
var layer: TileMapLayer

func _draw() -> void:
	var props := layer.tile_set.get_custom_data_layer_by_name("anchor") >= 0
	for cell: Vector2i in layer.get_used_cells():
		var data := layer.get_cell_tile_data(cell)
		if data == null or data.get_collision_polygons_count(0) == 0:
			continue
		var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
		var crop := Rect2(source.get_tile_texture_region(layer.get_cell_atlas_coords(cell)))
		var anchor := Vector2(data.get_custom_data("anchor")) if props else Vector2.ZERO
		var offset := -Vector2(data.texture_origin) - crop.size * 0.5 - anchor
		var size := crop.size
		if data.flip_h:
			size.x = -size.x
		draw_set_transform(to_local(layer.to_global(layer.map_to_local(cell) + anchor)))
		draw_texture_rect_region(source.texture, Rect2(offset, size), crop)
