extends SceneTree

## Requires a display and the local world packs. No world actors, saves or providers.
const SIZE := Vector2i(128, 80)
const PIVOTS: Array[Vector2i] = [Vector2i(40, 42), Vector2i(92, 42)]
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
	await _check_night(view, sky)
	sky.set_minute(720.0)
	sky._motes.hide()
	normal.show()
	mirrored.show()
	await _check_wind(view)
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

func _check_scales(view: SubViewport, reference: Image, effect: String) -> void:
	for scale: int in [3, 6]:
		var frame: Image = await _capture(view, scale)
		var enlarged: Image = reference.duplicate()
		enlarged.resize(frame.get_width(), frame.get_height(), Image.INTERPOLATE_NEAREST)
		if frame.get_data() != enlarged.get_data():
			_failures.append("Subpixel %s at %dx" % [effect, scale])

func _check_wind(view: SubViewport) -> void:
	var start := Time.get_ticks_msec()
	var first: Image = await _capture(view, 1)
	var moved: Array[bool] = [false, false]
	var frames: int = 0
	while Time.get_ticks_msec() - start < 4200:
		await create_timer(0.06).timeout
		var frame: Image = await _capture(view, 1)
		frames += 1
		for i: int in range(PIVOTS.size()):
			var foot := PIVOTS[i]
			var crown := Rect2i(foot - Vector2i(12, 26), Vector2i(24, 16))
			var trunk := Rect2i(foot - Vector2i(4, 3), Vector2i(8, 3))
			var green: int = 0
			for y: int in range(crown.position.y, crown.end.y):
				for x: int in range(crown.position.x, crown.end.x):
					var color := frame.get_pixel(x, y)
					if color.g > color.r * 1.15:
						green += 1
			var fixed: bool = frame.get_region(trunk).get_data() == first.get_region(trunk).get_data()
			if green < 120 or not fixed:
				_failures.append("Tree %d vanished or trunk shifted on sample %d" % [i, frames])
				return
			if frame.get_region(crown).get_data() != first.get_region(crown).get_data():
				moved[i] = true
	print("Wind samples: ", frames, ", canopies moved: ", moved)
	if moved.has(false):
		_failures.append("Canopy remained frozen during the wind cycle")
