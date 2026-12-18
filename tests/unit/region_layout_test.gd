extends "res://tests/test_case.gd"

func test_saved_seed_reproduces_layout_and_generation_does_not_accumulate() -> void:
	var first := RegionLayout.new()
	var second := RegionLayout.new()
	first.generate(274415)
	second.generate(274415)
	assert_eq(first.trees, second.trees)
	assert_eq(first.details, second.details)
	assert_eq(first.enemies, second.enemies)
	first.generate(274415)
	assert_eq(first.trees, second.trees)
	second.generate(731)
	assert_ne(first.trees, second.trees)
	assert_eq(first.tracks, second.tracks)
	assert_eq(first.passage, second.passage)
	assert_eq(first.roads, second.roads, "Town, roads and landmarks must remain authored.")

func test_wilderness_uses_faint_trails_with_encounters_off_the_main_roads() -> void:
	var layout := RegionLayout.new()
	layout.generate(274415)
	var bare_earth := 0
	for cell: Vector2i in layout.roads:
		if not RegionLayout.TOWN.has_point(cell):
			bare_earth += 1
			assert_true(layout.passage.has(cell), "Unexpected clearing at %s" % cell)
	assert_true(bare_earth < layout.tracks.size() / 2)
	var off_trail := 0
	for spawn: Dictionary in layout.enemies:
		if not layout.passage.has(spawn.cell):
			off_trail += 1
	assert_true(off_trail > layout.enemies.size() * 0.7)
	assert_eq(layout.enemies[0].species, &"goblin")
	assert_eq(layout.enemies[34].species, &"base_orc")

func test_forest_placement_keeps_routes_town_water_and_encounters_clear() -> void:
	for world_seed: int in [1, 274415, 2147483646]:
		var layout := RegionLayout.new()
		layout.generate(world_seed)
		assert_true(layout.trees.size() > 2000)
		assert_eq(layout.enemies.size(), 86)
		for tree: Dictionary in layout.trees:
			assert_true(RegionLayout.BOUNDS.has_point(tree.cell))
			assert_false(layout.is_reserved(tree.cell, 2))
		for spawn: Dictionary in layout.enemies:
			assert_false(RegionLayout.TOWN.grow(8).has_point(spawn.cell))
			assert_false(layout.is_water(spawn.cell))
			var site := layout.sites[spawn.site_id]
			assert_true(spawn.cell.distance_to(site.center) <= 4.0)
			assert_true(layout.is_reserved(spawn.cell))

func test_quest_sites_and_guard_slots_survive_seed_changes() -> void:
	var layout := RegionLayout.new()
	var previous := RegionLayout.new()
	previous.generate(1)
	for value: int in [274415, 2147483646]:
		layout.generate(value)
		assert_eq(layout.sites.size(), 40)
		var slots: Dictionary[String, bool] = {}
		var species: Dictionary[StringName, bool] = {}
		for site: RegionLayout.Site in layout.sites.values():
			assert_eq(site.anchors, previous.sites[site.id].anchors)
			assert_eq(site.roster.keys(), previous.sites[site.id].roster.keys())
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

func test_trails_reach_every_home_camp_and_crossing_without_entering_water() -> void:
	var layout := RegionLayout.new()
	layout.generate(274415)
	# The market place's cobbles join the streets that meet on it.
	var walkable: Dictionary[Vector2i, bool] = layout.roads.duplicate()
	walkable.merge(layout.passage)
	# The final steps across the grass between a site's anchors stay clear.
	for site: RegionLayout.Site in layout.sites.values():
		for y: int in range(-3, 4):
			walkable[site.center + Vector2i(0, y)] = true
	for cell: Vector2i in layout.stone:
		walkable[cell] = true
	var west_gate := Vector2i(RegionLayout.TOWN.position.x, 4)
	var visited: Dictionary[Vector2i, bool] = {west_gate: true}
	var queue: Array[Vector2i] = [west_gate]
	var index: int = 0
	while index < queue.size():
		var cell: Vector2i = queue[index]
		index += 1
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + direction
			if visited.has(next) or not walkable.has(next): continue
			if layout.is_water(next) and not layout.is_bridge(next): continue
			visited[next] = true
			queue.append(next)
	for site: RegionLayout.Site in layout.sites.values():
		for target: Vector2i in site.anchors.values():
			assert_true(visited.has(target), "Disconnected quest target at %s" % site.id)
	for home: Dictionary in RegionLayout.HOMES + RegionLayout.PUBLIC_BUILDINGS:
		assert_true(visited.has(home.cell + Vector2i(0, 3)), "Unreachable door: %s" % home.cell)
	for row: int in RegionLayout.BRIDGES:
		assert_true(visited.has(Vector2i(RegionLayout.river_left_at(row) + 4, row)))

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

func test_terrain_atlas_covers_every_neighbourhood_and_ignores_detached_corners() -> void:
	var terrain := RegionTerrain.new()
	var masks: Dictionary[int, bool] = {}
	for bits: int in range(512):
		var cells: Dictionary[Vector2i, bool] = {Vector2i.ZERO: true}
		for i: int in range(9):
			if bits & (1 << i):
				cells[Vector2i(1 - i % 3, 1 - floori(i / 3.0))] = true
		var mask: int = terrain._mask(cells, Vector2i.ZERO)
		masks[mask] = true
		assert_true(RegionTerrain.MASKS.has(mask))
		assert_eq(mask & 0b010111010, (bits | 16) & 0b010111010)
	assert_eq(masks.size(), 47)
	assert_eq(RegionTerrain.LANES.get_size(), Vector2(96, 128))

func test_tilled_beds_leave_streets_and_market_clear() -> void:
	var layout := RegionLayout.new()
	layout.generate(274415)
	for bed: Rect2i in [RegionTown.FIELD] + RegionTown.GARDENS:
		for y: int in range(bed.position.y, bed.end.y):
			for x: int in range(bed.position.x, bed.end.x):
				var cell := Vector2i(x, y)
				assert_false(layout.roads.has(cell) or layout.stone.has(cell),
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

func test_ground_details_repeat_and_keep_plants_off_water_fields_and_roads() -> void:
	var layout := RegionLayout.new()
	layout.generate(274415)
	var first := Node2D.new()
	var second := Node2D.new()
	RegionTerrain.new().build(first, layout)
	RegionTerrain.new().build(second, layout)
	var layer: TileMapLayer = first.get_node("GroundDetails")
	var repeat: TileMapLayer = second.get_node("GroundDetails")
	assert_true(layer.get_used_cells().size() > 0)
	assert_eq(layer.tile_map_data, repeat.tile_map_data)
	assert_eq(layer.tile_set.get_physics_layers_count(), 0)
	var crops: Array[Rect2i] = [RegionTown.FIELD]
	crops.append_array(RegionTown.GARDENS)
	var kinds: Dictionary[int, bool] = {}
	for cell: Vector2i in layer.get_used_cells():
		var row: int = layer.get_cell_atlas_coords(cell).y
		kinds[row] = true
		assert_false(layout.is_water(cell))
		if layout.roads.has(cell) or layout.stone.has(cell):
			assert_true(row in [RegionTerrain.Detail.GRAVEL, RegionTerrain.Detail.TRACK,
				RegionTerrain.MARKET_ROW], "Plant on the road at %s" % cell)
		for crop: Rect2i in crops:
			assert_false(crop.has_point(cell))
	assert_true(kinds.has(RegionTerrain.Detail.RUSH) and kinds.has(RegionTerrain.Detail.STRAW))
	first.free()
	second.free()

func test_market_row_stands_on_cobbles_and_faces_the_shoppers() -> void:
	var layout := RegionLayout.new()
	layout.generate(274415)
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
				assert_true(tile in layout.stone, "Market counter off the cobbles at %s" % tile)

func test_outer_trails_keep_treasure_stable_across_seeds() -> void:
	var layout := RegionLayout.new()
	var previous := RegionLayout.new()
	previous.generate(1)
	layout.generate(274415)
	assert_true(RegionLayout.BOUNDS.get_area() >= 2 * RegionLayout.INNER.get_area())
	assert_eq(layout.secrets, previous.secrets)
	assert_eq(layout.secrets.size(), 16)
	assert_eq(layout.trail_marks, previous.trail_marks)
	for id: StringName in layout.secrets:
		var secret := layout.secrets[id]
		assert_true(RegionLayout.BOUNDS.grow(-8).has_point(secret.cell))
		assert_false(layout.is_water(secret.cell))
		assert_false(RegionLayout.TOWN.has_point(secret.cell))
		if secret.mode == &"guard":
			assert_false(layout.sites[id].roster.is_empty())
		else:
			assert_false(layout.roads.has(secret.cell))
			assert_false(layout.passage.has(secret.cell))
