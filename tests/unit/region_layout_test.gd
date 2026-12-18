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
	assert_true(RegionLayout.SCENERY.trees.size() > 2000)
	assert_eq(layout.enemies.size(), 86)
	for tree: Dictionary in RegionLayout.SCENERY.trees:
		assert_true(RegionLayout.BOUNDS.has_point(tree.cell))
		assert_false(layout.is_water(tree.cell) or layout.is_road(tree.cell))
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
	var town := RegionTown.new()
	var image: Image = RegionArt.REKALA.get_image()
	var slots: Array[int] = []
	var buildings := RegionLayout.HOMES + RegionLayout.PUBLIC_BUILDINGS + RegionLayout.OUTBUILDINGS
	for building: Dictionary in buildings:
		var parent := Node2D.new()
		town._building(parent, building, "House")
		var house: Sprite2D = parent.get_node("House")
		assert_false(slots.has(building.art))
		slots.append(building.art)
		assert_eq(house.position, Vector2(building.cell * 8))
		var frame := Rect2i(house.region_rect)
		assert_true(Rect2i(Vector2i.ZERO, image.get_size()).encloses(frame))
		var half_width: int = 20 + building.extra * 4
		for y: int in range(-32, 0):
			# Hipped roofs narrow towards the ridge, above the full-width wall.
			var inset: int = 6 if y < -20 else 0
			for x: int in range(-half_width + inset, half_width - inset):
				var pixel := frame.position - Vector2i(house.offset) + Vector2i(x, y)
				assert_eq(image.get_pixelv(pixel).a, 1.0,
					"Gap in building %s at %s" % [building.cell, pixel])
		parent.free()

func test_tilled_beds_leave_streets_and_market_clear() -> void:
	for bed: Rect2i in [RegionTown.FIELD] + RegionTown.GARDENS:
		for y: int in range(bed.position.y, bed.end.y):
			for x: int in range(bed.position.x, bed.end.x):
				var cell := Vector2i(x, y)
				assert_false(layout.is_road(cell) or layout.is_stone(cell),
					"Planted over a street at %s" % cell)


func test_fence_arms_reach_the_adjacent_tile_on_every_turn_and_junction() -> void:
	var atlas: Image = RegionArt.REKALA.get_image()
	var art := RegionArt.new()
	for mask: int in range(16):
		var parent := Node2D.new()
		var centre := Vector2i(1, 1)
		var cells: Dictionary[Vector2i, bool] = {centre: true}
		var directions: Array[Vector2i] = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
		for bit: int in range(4):
			if mask & (1 << bit):
				cells[centre + directions[bit]] = true
		art.fence(parent, cells)
		var joint: Sprite2D = parent.get_node("Fence").get_child(0)
		var origin := Vector2i(joint.region_rect.position)
		for y: int in [1, 2, 4, 5]:
			assert_eq(atlas.get_pixelv(origin + Vector2i(0, y)).a, float(bool(mask & 8)))
			assert_eq(atlas.get_pixelv(origin + Vector2i(7, y)).a, float(bool(mask & 4)))
		for x: int in [2, 3, 4, 5]:
			if mask & 2:
				assert_eq(atlas.get_pixelv(origin + Vector2i(x, 0)).a, 1.0)
			if mask & 1:
				assert_eq(atlas.get_pixelv(origin + Vector2i(x, 7)).a, 1.0)
		parent.free()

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
	var market: Vector2 = RegionLayout.TOWN_PLACES.market
	var last: Vector2
	for index: int in RegionTown.STALL_OFFSETS.size():
		var foot: Vector2 = market + RegionTown.STALL_OFFSETS[index]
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
