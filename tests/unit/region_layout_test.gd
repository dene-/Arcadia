extends "res://tests/test_case.gd"

const REGION: PackedScene = preload("res://game/world/scenes/region.tscn")
var region: Node2D
var layout: RegionLayout

func before_each() -> void:
	region = REGION.instantiate()
	layout = RegionLayout.new()
	layout.bind(region)

func after_each() -> void:
	region.free()

func test_painted_cells_survive_binding_and_edits_change_surface_queries() -> void:
	var cell := Vector2i(-200, 15)
	var paths: TileMapLayer = region.get_node("Paths")
	var cobbles: TileMapLayer = region.get_node("Cobbles")
	var river: TileMapLayer = region.get_node("River")
	var wet: TileMapLayer = region.get_node("WetGrass")
	paths.set_cell(cell, 0, Vector2i(1, 4))
	var other := RegionLayout.new()
	other.bind(region)
	assert_true(other.is_road(cell))
	cobbles.set_cell(cell, 0, Vector2i(1, 9))
	assert_true(layout.is_stone(cell))
	assert_false(layout.is_road(cell))
	cobbles.erase_cell(cell)
	paths.set_cell(cell, 0, Vector2i(1, 14))
	assert_true(layout.is_soil(cell))
	assert_false(layout.is_road(cell))
	wet.set_cell(cell, 0, Vector2i.ONE)
	assert_true(layout.is_swamp(cell))
	var original_bank := layout.river_left_at(cell.y)
	river.set_cell(cell, 0, Vector2i(26, 4))
	assert_eq(layout.river_left_at(cell.y), cell.x)
	assert_true(layout.is_water(cell))
	assert_eq(river.get_cell_tile_data(cell).get_collision_polygons_count(0), 1)
	river.erase_cell(cell)
	assert_false(layout.is_water(cell))
	assert_eq(layout.river_left_at(cell.y), original_bank)

func test_fixed_forest_and_guards_keep_encounters_clear() -> void:
	assert_eq(region.get_node("Ground").get_used_rect(), RegionLayout.BOUNDS)
	assert_true(layout.treetops.size() > 2000)
	assert_eq(layout.enemies.size(), 86)
	for foot: Vector2 in layout.treetops:
		var cell := Vector2i(foot / 8.0)
		assert_true(RegionLayout.BOUNDS.has_point(cell))
		if not RegionLayout.TOWN.has_point(cell):
			assert_false(layout.is_water(cell) or layout.is_road(cell))
	for spawn: Dictionary in layout.enemies:
		assert_false(RegionLayout.TOWN.grow(8).has_point(spawn.cell))
		assert_false(layout.is_water(spawn.cell))
		assert_true(spawn.cell.distance_to(layout.sites[spawn.site_id].center) <= 4.0)

func test_quest_sites_and_guard_slots() -> void:
	assert_eq(layout.sites.size(), 40)
	var slots: Dictionary[String, bool] = {}
	var species: Dictionary[StringName, bool] = {}
	for site: RegionLayout.Site in layout.sites.values():
		assert_eq(site.anchors.size(), 3)
		assert_true(RegionLayout.BOUNDS.has_point(site.center))
	for spawn: Dictionary in layout.enemies:
		var key := "%s/%s" % [spawn.site_id, spawn.slot]
		assert_false(slots.has(key))
		slots[key] = true
		species[spawn.species] = true
		assert_eq(layout.sites[spawn.site_id].roster[spawn.slot], spawn.species)
	assert_eq(species.size(), 8)
	assert_true(layout.sites.hare_well.roster.is_empty())
	assert_true(layout.sites.high_spring.roster.is_empty())

func test_cottage_patterns_reference_real_tiles_and_visible_alternatives() -> void:
	var tiles: TileSet = load("res://game/resources/world/town_tileset.tres")
	for pattern: TileMapPattern in [
		load("res://game/resources/world/cottage_walls_pattern.tres"),
		load("res://game/resources/world/cottage_roof_pattern.tres"),
	]:
		assert_false(pattern.is_empty())
		for cell: Vector2i in pattern.get_used_cells():
			var source: TileSetAtlasSource = tiles.get_source(pattern.get_cell_source_id(cell))
			var coords: Vector2i = pattern.get_cell_atlas_coords(cell)
			assert_true(source.has_tile(coords))
			assert_true(source.has_alternative_tile(coords, pattern.get_cell_alternative_tile(cell)))

func test_buildings_have_distinct_complete_frontages_at_their_collision_width() -> void:
	var image: Image = RegionArt.REKALA.get_image()
	var slots: Array[Vector2] = []
	var walls: Dictionary[Rect2, int] = {}
	for house: RegionLayout.ObjectScene in layout.objects:
		if house.surface != "buildings":
			continue
		assert_false(slots.has(house.region_rect.position))
		slots.append(house.region_rect.position)
		walls[house.region_rect] = int(house.get_node("Base/CollisionShape2D").shape.size.x / 2)
	var barns: TileMapLayer = region.get_node("Outbuildings")
	for cell: Vector2i in barns.get_used_cells():
		var source: TileSetAtlasSource = barns.tile_set.get_source(barns.get_cell_source_id(cell))
		var crop := source.get_tile_texture_region(barns.get_cell_atlas_coords(cell))
		var points := barns.get_cell_tile_data(cell).get_collision_polygon_points(0, 0)
		walls[Rect2(crop)] = int((points[1].x - points[0].x) / 2)
	for rect: Rect2 in walls:
		var frame := Rect2i(rect)
		assert_true(Rect2i(Vector2i.ZERO, image.get_size()).encloses(frame))
		var half_width := walls[rect]
		for y: int in range(-32, 0):
			# Hipped roofs narrow towards the ridge, above the full-width wall.
			var inset: int = 6 if y < -20 else 0
			for x: int in range(-half_width + inset, half_width - inset):
				var pixel := frame.position + Vector2i(48, 72) + Vector2i(x, y)
				assert_eq(image.get_pixelv(pixel).a, 1.0,
					"Gap in building %s at %s" % [frame, pixel])
	assert_eq(walls.size(), 18)

func test_tilled_beds_leave_streets_and_market_clear() -> void:
	for bed: Rect2i in [RegionTown.FIELD] + RegionTown.GARDENS:
		for y: int in range(bed.position.y, bed.end.y):
			for x: int in range(bed.position.x, bed.end.x):
				var cell := Vector2i(x, y)
				assert_false(layout.is_road(cell) or layout.is_stone(cell),
					"Planted over a street at %s" % cell)


func test_fences_and_woodland_are_paintable_with_collision() -> void:
	var woodland: TileMapLayer = region.get_node("Woodland")
	var fences: TileMapLayer = region.get_node("Fences")
	assert_true(woodland.get_used_cells().size() > 3000)
	assert_true(fences.get_used_cells().size() > 300)
	for layer: TileMapLayer in [woodland, fences]:
		assert_true(layer.y_sort_enabled)
		for cell: Vector2i in layer.get_used_cells():
			assert_true(layer.get_cell_tile_data(cell).get_collision_polygons_count(0) > 0)
	assert_false(region.has_node("Trees"))
	assert_eq(woodland.get_used_cells().size(), layout.treetops.size())
	for cell: Vector2i in woodland.get_used_cells():
		var tile := woodland.get_cell_tile_data(cell)
		var anchor: Vector2i = tile.get_custom_data("anchor")
		var points := tile.get_collision_polygon_points(0, 0)
		assert_eq(tile.y_sort_origin, anchor.y)
		assert_eq((points[2] + points[3]) / 2.0, Vector2(anchor))
	var first: Vector2i = woodland.get_used_cells()[0]
	var offset := Vector2(woodland.get_cell_tile_data(first).get_custom_data("anchor"))
	var foot := woodland.to_global(woodland.map_to_local(first) + offset)
	assert_true(layout.treetops.has(foot))
	var moved := woodland.get_used_rect().end
	woodland.set_cell(moved, woodland.get_cell_source_id(first),
		woodland.get_cell_atlas_coords(first), woodland.get_cell_alternative_tile(first))
	woodland.erase_cell(first)
	layout.bind(region)
	assert_false(layout.treetops.has(foot))
	assert_true(layout.treetops.has(woodland.to_global(woodland.map_to_local(moved) + offset)))

func test_ground_details_keep_plants_off_water_fields_and_roads() -> void:
	var layer: TileMapLayer = region.get_node("GroundDetails")
	assert_true(layer.get_used_cells().size() > 0)
	assert_eq(layer.tile_set.get_physics_layers_count(), 0)
	var crops: Array[Rect2i] = [RegionTown.FIELD]
	crops.append_array(RegionTown.GARDENS)
	var kinds: Dictionary[int, bool] = {}
	for cell: Vector2i in layer.get_used_cells():
		var row: int = layer.get_cell_atlas_coords(cell).y
		kinds[row] = true
		assert_false(layout.is_water(cell))
		if layout.is_road(cell) or layout.is_stone(cell):
			assert_true(row in [6, 9, 14], "Plant on the road at %s" % cell)
		for crop: Rect2i in crops:
			assert_false(crop.has_point(cell))
	assert_true(kinds.has(3) and kinds.has(8))

func test_market_row_stands_on_cobbles_and_faces_the_shoppers() -> void:
	var market: Vector2 = layout.town.market
	var last: Vector2
	for index: int in layout.stalls.size():
		var foot: Vector2 = layout.stalls[index].global_position
		if index > 0:
			assert_true(foot.x - last.x >= 32 and foot.x - last.x <= 38)
		last = foot
		assert_true(foot.y < market.y)
		for y: int in range(-9, 1):
			for x: int in range(-13, 14):
				var tile := Vector2i(((foot + Vector2(x, y)) / 8.0).floor())
				assert_true(layout.is_stone(tile), "Market counter off the cobbles at %s" % tile)

func test_outer_trails_keep_treasure_off_roads() -> void:
	assert_eq(layout.secrets.size(), 16)
	for id: StringName in layout.secrets:
		var secret := layout.secrets[id]
		assert_true(RegionLayout.BOUNDS.grow(-8).has_point(secret.cell))
		assert_false(layout.is_water(secret.cell))
		assert_false(RegionLayout.TOWN.has_point(secret.cell))
		if secret.mode == &"guard":
			assert_false(layout.sites[id].roster.is_empty())
		else:
			assert_false(layout.is_road(secret.cell))

func test_scene_instances_drive_placements_after_editing() -> void:
	var house: Node2D = region.get_node("Houses/Alchemist")
	var actor: Node2D = region.get_node("Residents/MirelleVoss")
	var guard: Node2D = region.get_node("Enemies/Enemy27")
	for item: Node2D in [house, actor, guard]:
		assert_eq(item.owner, region)
		assert_false(item.scene_file_path.is_empty())
		item.position += Vector2(16, 8)
	var extra: Node2D = load(house.scene_file_path).instantiate()
	region.add_child(extra)
	extra.owner = region
	extra.building_id = ""
	extra.position = Vector2(111, 222)
	layout.bind(region)
	assert_eq(layout.entrances.alchemist, house.position)
	assert_true(layout.objects.has(extra))
	assert_eq(house.get_node("Base").global_position.x, house.position.x)
	assert_true(layout.actors.has(actor))
	assert_eq(layout.enemies[27].cell, Vector2i(guard.position / 8.0))

func test_new_resident_instance_defaults_to_an_independent_visitor() -> void:
	var scene: PackedScene = load("res://game/world/scenes/objects/resident.tscn")
	var visitor: RegionLayout.ActorPlacement = scene.instantiate()
	var data := visitor.actor_data(TownPopulation.new())
	assert_eq(visitor.resident_id, "")
	assert_not_null(data.sprite_frames)
	assert_null(data.profile)
	assert_ne(data, visitor.visitor_data)
	visitor.free()

func test_static_props_use_shared_atlas_tiles_with_footprints() -> void:
	var palette: TileSet = region.get_node("Props").tile_set
	var kinds: Dictionary[String, bool] = {}
	for layer: TileMapLayer in layout.prop_layers:
		assert_eq(layer.tile_set, palette)
		assert_true(layer.y_sort_enabled)
		for cell: Vector2i in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			var kind: String = data.get_custom_data("kind")
			var anchor: Vector2i = data.get_custom_data("anchor")
			assert_eq(data.y_sort_origin, anchor.y)
			kinds[kind] = true
			if data.get_collision_polygons_count(0) > 0:
				var points := data.get_collision_polygon_points(0, 0)
				assert_eq((points[0].x + points[2].x) / 2.0, float(anchor.x))
	for kind: String in ["pillar", "menhir", "boulder", "boulder_mossy", "furnace",
			"quench", "anvil", "weapon_bin", "weapon_crate", "bucket", "sawhorse"]:
		assert_true(kinds.has(kind), "Missing painted prop %s" % kind)
	for source_index: int in palette.get_source_count():
		assert_true(palette.get_source(palette.get_source_id(source_index)) is TileSetAtlasSource)
