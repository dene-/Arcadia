extends "res://tests/test_case.gd"

func test_surface_precedence_and_weather() -> void:
	var area := Soundscape.new()
	area.layout = RegionLayout.new()
	var bridge := Vector2(RegionLayout.river_left_at(4) * 8, 32)
	area.sky.weather = "downpour"
	assert_eq(area.surface(bridge, &"outdoors"), "bridge")
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "mud")
	area.sky.weather = "snow"
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "snow")
	area.sky.weather = "clear"
	area.sky.season = "autumn"
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "leaves")
	area.layout.roads[Vector2i.ZERO] = true
	assert_eq(area.surface(Vector2.ZERO, &"outdoors"), "dirt")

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

func test_mixer_routes_and_imported_loops() -> void:
	for bus: StringName in AudioMix.BUSES:
		assert_true(AudioServer.get_bus_index(bus) >= 0, String(bus))
	for key: String in ["battle", "rekala", "water", "rain", "charge", "fallen", "farewell"]:
		var stream := load(AudioMix.ROOT + key + ".ogg") as AudioStreamOggVorbis
		assert_not_null(stream)
		assert_eq(stream.loop, key not in ["fallen", "farewell"])

func test_footsteps_have_four_material_variants() -> void:
	for material: String in ["grass", "leaves", "dirt", "soil", "stone", "bridge", "wood",
			"parquet", "mud", "swamp", "snow"]:
		for index: int in 4:
			var path := AudioMix.ROOT + "step_%s%d.wav" % [material, index]
			assert_true(ResourceLoader.exists(path), path)
