extends "res://tests/test_case.gd"

func test_sun_casts_shorter_shadows_between_morning_and_evening() -> void:
	var morning := RegionAtmosphere.sun_projection(7.0)
	var noon := RegionAtmosphere.sun_projection(13.0)
	var evening := RegionAtmosphere.sun_projection(19.0)
	assert_true(morning.x < 0 and evening.x > 0)
	assert_true(is_zero_approx(noon.x))
	assert_true(noon.length() < morning.length() and noon.length() < evening.length())
	assert_true(noon.y > 0.0)

func test_lamps_and_particles_follow_the_clock_and_door_changes() -> void:
	var sky := RegionAtmosphere.new()
	sky.lamp(Vector2.ZERO, 32.0)
	var light: PointLight2D = sky.get_node("Lantern0")
	assert_false(light.enabled)
	sky.set_minute(19.5 * 60)
	assert_true(light.enabled)
	var dusk: float = light.energy
	assert_true(dusk > 0.0)
	sky.set_minute(23 * 60)
	assert_true(light.energy > dusk)
	assert_eq(sky.ambient.color, RegionAtmosphere.NIGHT)
	assert_eq(sky._motes.night, 1.0)
	assert_eq(sky._sun_shadows.self_modulate.a, 0.0)
	var room := InteriorLighting.new()
	sky.set_minute(23 * 60, room)
	assert_false(light.enabled)
	assert_false(sky._motes.visible)
	assert_eq(sky.ambient.color, RegionAtmosphere.INTERIOR_NIGHT)
	sky.set_minute(23 * 60)
	room.free()
	assert_true(light.enabled)
	assert_true(sky._motes.visible)
	sky.set_minute(1440 + 720)
	assert_false(light.enabled)
	assert_eq(sky.ambient.color, Color.WHITE)
	assert_true(sky._sun_shadows.self_modulate.a > 0.0)
	sky.free()

func test_atmosphere_instances_do_not_share_clock_or_material_state() -> void:
	var morning := RegionAtmosphere.new()
	var evening := RegionAtmosphere.new()
	morning.set_minute(7 * 60)
	evening.set_minute(19 * 60)
	assert_ne(morning._shade.get_shader_parameter("projection"),
		evening._shade.get_shader_parameter("projection"))
	morning.free()
	evening.free()

func test_switching_rooms_in_the_same_minute_moves_the_active_lights() -> void:
	var sky := RegionAtmosphere.new()
	var first := InteriorLighting.new()
	var second := InteriorLighting.new()
	var table := Sprite2D.new()
	first.fixture(table, Vector2i(-4, -15), InteriorLighting.Source.CANDLE)
	var candle: Sprite2D = table.get_child(0)
	sky.set_minute(720, first)
	assert_true(first.visible)
	assert_eq(sky.ambient.color, RegionAtmosphere.INTERIOR_DAY)
	assert_eq(candle.frame_coords.y, InteriorLighting.Source.UNLIT)
	sky.set_minute(1320, first)
	assert_eq(candle.frame_coords.y, InteriorLighting.Source.CANDLE)
	assert_eq(sky.ambient.color, RegionAtmosphere.INTERIOR_NIGHT)
	sky.set_minute(1320, second)
	assert_false(first.visible or candle.visible or first.is_processing())
	assert_true(second.visible)
	sky.set_minute(1320)
	assert_false(second.visible or second.is_processing())
	assert_eq(sky.ambient.color, RegionAtmosphere.NIGHT)
	sky.free()
	first.free()
	second.free()
	table.free()

func test_window_light_stops_at_partitions_and_stays_within_the_room() -> void:
	var bounds := Rect2i(-56, -32, 112, 64)
	var walls: Array[Rect2] = [Rect2(-14, -32, 5, 32), Rect2(0, -8, 56, 16)]
	var left := InteriorLighting._window_bounds(bounds, walls, -40)
	var right := InteriorLighting._window_bounds(bounds, walls, 16)
	assert_eq(left.end.x, -14)
	assert_eq(right.position.x, -9)
	assert_eq(right.end.y, -8)
	assert_eq(left.end.y, bounds.end.y)

func test_lamps_use_five_bands_and_a_transparent_edge() -> void:
	var sky := RegionAtmosphere.new()
	var cookie: Image = sky.lamp_texture(104).get_image()
	var levels: Dictionary = {}
	for x: int in cookie.get_width():
		levels[cookie.get_pixel(x, 52).a] = true
	assert_eq(levels.size(), 6)
	assert_eq(cookie.get_pixel(0, 52).a, 0.0)
	assert_eq(cookie.get_pixel(52, 52).a, 1.0)
	sky.free()
