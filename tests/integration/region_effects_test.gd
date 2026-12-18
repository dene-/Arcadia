extends SceneTree

## Requires a display and the local world packs. No world actors, saves or providers.
const SIZE := Vector2i(128, 112)
const PIVOTS: Array[Vector2i] = [Vector2i(40, 46), Vector2i(92, 46)]
var _failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Region effects checks require a rendered run.")
		quit(1)
		return
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(view)
	var scene := Node2D.new()
	view.add_child(scene)
	var floor_rect := ColorRect.new()
	floor_rect.size = SIZE
	floor_rect.color = Color.WHITE
	floor_rect.z_index = -10
	scene.add_child(floor_rect)
	var sky := RegionAtmosphere.new()
	scene.add_child(sky)
	var art := RegionArt.new()
	art.atmosphere = sky
	var normal := art.prop(scene, "tree", PIVOTS[0])
	var mirrored := art.prop(scene, "tree_fruit", PIVOTS[1], true)
	normal.hide()
	mirrored.hide()
	await _check_shadows(view, sky)
	await _check_overlap(view, sky, art, scene)
	await _check_night(view, sky)
	await _check_interior(view, scene, sky)
	sky.set_minute(720.0)
	# Isolate sprite pixels from shadows and motes for exact frame comparisons.
	sky.hide()
	await _check_detail(view, scene, art)
	normal.show()
	mirrored.show()
	var trees: Array[Sprite2D] = [normal, mirrored,
		art.prop(scene, "willow", Vector2(40, 100)),
		art.prop(scene, "willow", Vector2(92, 100), true)]
	await _check_wind(view, trees, sky.canopy)
	for failure: String in _failures:
		push_error(failure)
	print("Region effects failures: ", _failures)
	view.free()
	quit(0 if _failures.is_empty() else 1)

func _capture(view: SubViewport, scale: int) -> Image:
	view.size = SIZE * scale
	view.canvas_transform = Transform2D.IDENTITY.scaled(Vector2.ONE * scale)
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func _check_shadows(view: SubViewport, sky: RegionAtmosphere) -> void:
	for hour: int in [7, 13, 17]:
		sky.set_minute(hour * 60)
		sky._motes.hide()
		var reference: Image = await _capture(view, 1)
		var direction: int = signi(13 - hour)
		for foot: Vector2i in PIVOTS:
			var offset := Vector2i(-direction * 14, 7 if direction != 0 else 4)
			var sample: Color = reference.get_pixelv(foot + offset)
			if sample.r >= reference.get_pixel(0, 0).r - 0.05:
				_failures.append("Missing projected tree shadow at %s, hour %d" % [foot, hour])
		await _check_scales(view, reference, "shadow at hour %d" % hour)

func _check_overlap(view: SubViewport, sky: RegionAtmosphere, art: RegionArt, scene: Node2D) -> void:
	sky.set_minute(7 * 60)
	sky._motes.hide()
	var single: Image = await _capture(view, 1)
	# Offset a second tree so the crowns intersect beyond the contact shading.
	var offset := Vector2i(8, 0)
	art.prop(scene, "tree", PIVOTS[0] + offset).hide()
	var both: Image = await _capture(view, 1)
	var overlap: int = 0
	for y: int in range(7, 13):
		for x: int in range(-28, 4):
			var pixel := PIVOTS[0] + Vector2i(x, y)
			var left := single.get_pixelv(pixel)
			var right := single.get_pixelv(pixel - offset)
			if left == single.get_pixel(0, 0) or left != right:
				continue
			overlap += 1
			if both.get_pixelv(pixel) != left:
				_failures.append("Overlapping shadows darkened the ground at %s" % pixel)
				return
	if overlap == 0:
		_failures.append("No overlapping shadows in the test patch")
	await _check_scales(view, both, "overlapping shadows")

func _check_night(view: SubViewport, sky: RegionAtmosphere) -> void:
	sky.lamp(Vector2(68, 34), 32.0)
	sky.set_minute(1380)
	# Freeze flicker and movement so only the display scale changes.
	sky.set_process(false)
	sky._motes.set_process(false)
	sky._motes._time = 3.2
	sky._motes.queue_redraw()
	var reference: Image = await _capture(view, 1)
	if reference.get_pixel(68, 34).r <= reference.get_pixel(0, 0).r:
		_failures.append("Lamp did not light the ground")
	await _check_scales(view, reference, "night lighting")
	sky._motes.hide()
	var without_motes: Image = await _capture(view, 1)
	if reference.get_data() == without_motes.get_data():
		_failures.append("No fireflies visible in the test patch")

func _check_interior(view: SubViewport, scene: Node2D, sky: RegionAtmosphere) -> void:
	var room := Node2D.new()
	room.position = Vector2(64, 56)
	room.y_sort_enabled = true
	scene.add_child(room)
	var plan := TownInteriorLayout.create("butcher", 274415, "test")
	var lights := InteriorArt.new().build(room, plan, "butcher")
	# Compare the same two floor pixels across hours so wood grain cannot fake movement.
	var morning_patch := Vector2i(95, 43)
	var noon_patch := Vector2i(111, 43)
	var morning: Image
	for hour: int in [8, 13, 19, 23]:
		sky.set_minute(hour * 60, lights)
		lights.set_process(false)
		await RenderingServer.frame_post_draw
		var reference: Image = await _capture(view, 1)
		await _check_scales(view, reference, "interior at hour %d" % hour)
		if hour == 8:
			morning = reference
		if hour == 13:
			if morning.get_pixelv(morning_patch).g <= reference.get_pixelv(morning_patch).g + 0.1:
				_failures.append("Missing morning shaft west of the window")
			if reference.get_pixelv(noon_patch).g <= morning.get_pixelv(noon_patch).g + 0.1:
				_failures.append("Missing midday shaft beneath the window")
		if hour == 23:
			lights._process(0.35)
			var flicker := await _capture(view, 1)
			if flicker.get_data() == reference.get_data():
				_failures.append("Indoor firelight stayed frozen")
			await _check_scales(view, flicker, "moving flames")
	var winter: float = 21 * 1440.0 + 720.0
	sky.set_minute(winter, lights, "blizzard")
	if sky._rain.visible or sky._motes.visible:
		_failures.append("Weather crossed the threshold")
	for weather: String in ["blizzard", "downpour", "fog"]:
		sky.set_minute(winter, null, weather)
		sky._rain.set_process(false)
		if not sky._rain.visible or sky._motes.visible:
			_failures.append("Incorrect outdoor particles during " + weather)
		var frame: Image = await _capture(view, 1)
		await _check_scales(view, frame, weather)
		sky._rain._process(0.5)
		var moved: Image = await _capture(view, 1)
		if moved.get_data() == frame.get_data():
			_failures.append("Frozen precipitation during " + weather)
	sky.set_minute(720.0)
	room.free()

func _check_scales(view: SubViewport, reference: Image, effect: String) -> void:
	for scale: int in [3, 6]:
		var frame: Image = await _capture(view, scale)
		var enlarged: Image = reference.duplicate()
		enlarged.resize(frame.get_width(), frame.get_height(), Image.INTERPOLATE_NEAREST)
		if frame.get_data() != enlarged.get_data():
			_failures.append("Subpixel %s at %dx" % [effect, scale])

func _check_detail(view: SubViewport, scene: Node2D, art: RegionArt) -> void:
	var house := art.village(scene, Rect2i(384, 0, 96, 72), Vector2(64, 80))
	var reference: Image = await _capture(view, 1)
	await _check_scales(view, reference, "weathered plaster and beams")
	house.material = null
	var original: Image = await _capture(view, 1)
	if original.get_data() == reference.get_data():
		_failures.append("Building surface shader left the atlas unchanged")
	house.free()

func _check_wind(view: SubViewport, trees: Array[Sprite2D], wind: ShaderMaterial) -> void:
	# Use the original atlas sprites as the reference, including their outermost texels.
	for tree: Sprite2D in trees:
		tree.material = null
	var still: Image = await _capture(view, 1)
	for tree: Sprite2D in trees:
		tree.material = wind
	var first: Image = await _capture(view, 1)
	var moved: Array[bool] = []
	moved.resize(trees.size())
	moved.fill(false)
	var frames: int = 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 5200:
		await create_timer(0.06).timeout
		var frame: Image = await _capture(view, 1)
		frames += 1
		for i: int in range(trees.size()):
			var foot := Vector2i(trees[i].position)
			var crown := Rect2i(foot - Vector2i(24, 44), Vector2i(48, 37))
			var trunk := Rect2i(foot - Vector2i(12, 7), Vector2i(24, 7))
			if frame.get_region(trunk).get_data() != still.get_region(trunk).get_data():
				_failures.append("Tree %d trunk shifted on sample %d" % [i, frames])
				return
			var pixels := frame.get_region(crown).get_data()
			var intact: bool = false
			for dx: int in [-1, 0, 1]:
				var source := Rect2i(crown.position + Vector2i(dx, 0), crown.size)
				if pixels == still.get_region(source).get_data():
					intact = true
					break
			if not intact:
				_failures.append("Tree %d crown sheared or clipped on sample %d" % [i, frames])
				return
			if pixels != first.get_region(crown).get_data():
				moved[i] = true
	print("Wind samples: ", frames, ", canopies moved: ", moved)
	if moved.has(false):
		_failures.append("Canopy remained frozen during the wind cycle")
