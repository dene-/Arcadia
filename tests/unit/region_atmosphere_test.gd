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
	assert_eq(sky._shade.get_shader_parameter("strength"), 0.0)
	sky.set_minute(23 * 60, true)
	assert_false(light.enabled)
	assert_false(sky._motes.visible)
	assert_eq(sky.ambient.color, RegionAtmosphere.INTERIOR)
	sky.set_minute(23 * 60, false)
	assert_true(light.enabled)
	assert_true(sky._motes.visible)
	sky.set_minute(1440 + 720)
	assert_false(light.enabled)
	assert_eq(sky.ambient.color, Color.WHITE)
	assert_true(sky._shade.get_shader_parameter("strength") > 0.0)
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
