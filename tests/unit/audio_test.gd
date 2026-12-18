extends "res://tests/test_case.gd"

func test_surface_precedence_and_weather() -> void:
	var area := Soundscape.new()
	area.layout = RegionLayout.new()
	var bridge := Vector2(62 * 8, 32)
	area.layout.bridges.append(Rect2i(62, 3, 9, 3))
	area.sky.weather = "downpour"
	assert_eq(area.surface(bridge, &"outdoors"), "bridge")
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "mud")
	area.sky.weather = "snow"
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "snow")
	area.sky.weather = "clear"
	area.sky.season = "autumn"
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "leaves")
	var region: Node = load("res://game/world/scenes/region.tscn").instantiate()
	area.layout.bind(region)
	region.get_node("Cobbles").erase_cell(Vector2i.ZERO)
	region.get_node("Paths").set_cell(Vector2i.ZERO, 0, Vector2i(1, 4))
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "dirt")
	region.free()

func test_occupied_market_and_night_change_score() -> void:
	var area := Soundscape.new()
	var point: Vector2 = RegionLayout.TOWN_PLACES.market
	assert_eq(area.theme(point, &"outdoors"), "rekala")
	area.trading = true
	assert_eq(area.theme(point, &"outdoors"), "market")
	area.trading = false
	area.sky.night = true
	assert_eq(area.theme(point, &"outdoors"), "lanterns")
	assert_eq(area.theme(TownCemetery.ORIGIN, &"outdoors"), "cemetery")

func test_wilderness_score_follows_landmarks_and_wetland() -> void:
	var area := Soundscape.new()
	area.layout = RegionLayout.new()
	var region: Node = load("res://game/world/scenes/region.tscn").instantiate()
	area.layout.bind(region)
	for id: StringName in [&"low_barrow", &"lost_choir", &"rush_graves", &"wolf_crag"]:
		var point := area.layout.sites[id].position_for(&"visit")
		var expected := {"low_barrow": "cemetery", "lost_choir": "stones",
			"rush_graves": "mire", "wolf_crag": "woods"}
		assert_eq(area.theme(point, &"outdoors"), expected[id])
	region.free()

func test_mixer_routes_and_imported_loops() -> void:
	for bus: StringName in AudioMix.BUSES:
		assert_true(AudioServer.get_bus_index(bus) >= 0, String(bus))
	for key: String in ["battle", "rekala", "water", "rain", "charge", "fallen", "farewell"]:
		var stream := load(AudioMix.ROOT + key + ".ogg") as AudioStreamOggVorbis
		assert_not_null(stream)
		assert_eq(stream.loop, key not in ["fallen", "farewell"])

func test_footsteps_have_eight_material_variants() -> void:
	for material: String in ["grass", "leaves", "dirt", "soil", "stone", "bridge", "wood",
			"parquet", "mud", "swamp", "snow"]:
		for index: int in 8:
			var path := AudioMix.ROOT + "step_%s%d.wav" % [material, index]
			assert_true(ResourceLoader.exists(path), path)

func test_field_phrases_leave_room_for_ambience_and_yield_to_combat() -> void:
	var score := ExplorationScore.new()
	score.random.seed = 32
	assert_eq(score.advance("woods", .2, true, false), "")
	assert_eq(score.advance("woods", 8, true, true), "")
	var first := score.advance("woods", .2, true, false)
	assert_true(first.begins_with("field_woods"))
	assert_eq(score.advance("woods", 60, true, false), "")
	assert_eq(score.advance("river", 1, true, false), "")
	var second := score.advance("woods", 30, true, false)
	assert_true(second.begins_with("field_woods"))
	assert_ne(second, first)
	assert_eq(score.advance("woods", 60, true, false), "")
	assert_eq(score.advance("woods", 30, true, false), "woods")
	assert_eq(score.advance("battle", .01, true, false), "battle")
	assert_eq(score.advance("woods", .1, true, false), "")

func test_field_variations_are_one_shots() -> void:
	for name: String in ExplorationScore.FIELDS:
		for take: int in 3:
			var path := AudioMix.ROOT + "field_%s%d.ogg" % [name, take]
			var stream := load(path) as AudioStreamOggVorbis
			assert_not_null(stream)
			assert_false(stream.loop)
			assert_true(stream.get_length() > 5)

func test_step_bag_exhausts_takes_without_boundary_repeats() -> void:
	var mix := AudioMix.new()
	mix.random.seed = 4332
	var last := ""
	for cycle: int in 6:
		var heard := {}
		for step: int in 8:
			var key := mix.variation("step_stone")
			assert_ne(key, last)
			assert_false(heard.has(key))
			heard[key] = true
			last = key
	mix.free()
