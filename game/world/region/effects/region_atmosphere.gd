@tool
class_name RegionAtmosphere
extends Node2D

## Scene-local materials keep the editor preview, live world and test viewports independent.
const SHADOW: Shader = preload("res://game/world/region/effects/projected_shadow.gdshader")
const CANOPY: Shader = preload("res://game/world/region/effects/canopy.gdshader")
const WIND: Shader = preload("res://game/world/region/effects/wind.gdshader")
const WINDOWS: Shader = preload("res://game/world/region/effects/window_light.gdshader")
const PROPS: Shader = preload("res://game/world/region/effects/season_props.gdshader")
const NIGHT := Color(0.48, 0.53, 0.7)
const INTERIOR_DAY := Color(0.91, 0.87, 0.82)
const INTERIOR_NIGHT := Color(0.46, 0.48, 0.65)
const LAMP_STEP := 1.0 / 12.0

var ambient := CanvasModulate.new()
var ground := ShaderMaterial.new()
var buildings := ShaderMaterial.new()
var plants := ShaderMaterial.new()
var exposed := ShaderMaterial.new()
var _grade := ShaderMaterial.new()
var _outdoor_layer: CanvasLayer
var _season: int = -1
var canopy := ShaderMaterial.new()
var woodland := ShaderMaterial.new()
var grasses := ShaderMaterial.new()
var crops := ShaderMaterial.new()
var _sun_shadows := CanvasGroup.new()
var _shade := ShaderMaterial.new()
var _panes := ShaderMaterial.new()
var _motes := AmbientMotes.new()
var _rain := TownPrecipitation.new()
var _weather: String = "clear"
var _lamps: Array[PointLight2D] = []
var _contacts: Array[Rect2] = []
var _cookies: Dictionary[int, Texture2D] = {}
var _occlusion: Dictionary[Vector2i, Texture2D] = {}
var _night: float = 0.0
var _minute: int = -1
var _room: InteriorLighting
var _time: float = 0.0
var _elapsed: float = 0.0

func _init() -> void:
	z_index = -2
	ground.shader = preload("res://game/world/region/effects/ground.gdshader")
	_grade.shader = preload("res://game/world/region/effects/season_grade.gdshader")
	buildings.shader = PROPS
	buildings.set_shader_parameter("building", true)
	plants.shader = PROPS
	plants.set_shader_parameter("plant", true)
	exposed.shader = PROPS
	canopy.shader = CANOPY
	woodland.shader = preload("res://game/world/region/effects/woodland.gdshader")
	grasses.shader = WIND
	grasses.set_shader_parameter("amplitude", 0.95)
	crops.shader = WIND
	crops.set_shader_parameter("field", true)
	crops.set_shader_parameter("amplitude", 1.25)
	# One opaque silhouette mask for the whole sun. Apply its opacity once so
	# overlapping casters never multiply the shade. Contacts stay underneath.
	_sun_shadows.name = "SunShadows"
	add_child(_sun_shadows)
	_shade.shader = SHADOW
	_panes.shader = WINDOWS
	ambient.name = "Ambient"
	add_child(ambient)
	_motes.name = "Motes"
	add_child(_motes)
	add_child(_rain)
	set_minute(720.0)

func set_layout(layout: RegionLayout) -> void:
	_motes.layout = layout

func add_outdoor_grade() -> void:
	_outdoor_layer = CanvasLayer.new()
	_outdoor_layer.layer = 0
	_outdoor_layer.visible = _season != 0 and _room == null
	add_child(_outdoor_layer)
	var grade := ColorRect.new()
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = _grade
	_outdoor_layer.add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## A single update per game minute, plus immediate changes on door transitions.
func set_minute(value: float, room: InteriorLighting = null, weather: String = "clear",
		season: int = -1) -> void:
	var minute: int = posmod(floori(value), 1440)
	if season < 0:
		season = TownClimate.season_index(value)
	if _season == season and _minute == minute and _room == room and _weather == weather:
		return
	if season != _season:
		_season = season
		for surface: ShaderMaterial in [ground, canopy, woodland, grasses, crops,
				buildings, plants, exposed, _grade]:
			surface.set_shader_parameter("season", season)
	_minute = minute
	_weather = weather
	if is_instance_valid(_room) and _room != room:
		_room.deactivate()
	_room = room
	var indoors: bool = room != null
	if _outdoor_layer != null:
		_outdoor_layer.visible = not indoors and season != 0
	var hour: float = TownClimate.solar_hour(value, season)
	var day: float = smoothstep(5.0, 8.0, hour) * (1.0 - smoothstep(18.0, 21.0, hour))
	var gold: float = 4.0 * day * (1.0 - day)
	var sky := NIGHT.lerp(Color.WHITE, day).lerp(Color(1.05, 0.74, 0.57), gold * 0.78)
	if indoors:
		var tint := INTERIOR_NIGHT.lerp(INTERIOR_DAY, day)
		ambient.color = tint.lerp(Color(0.91, 0.61, 0.46), gold * 0.65)
		room.illuminate(self, day, sun_projection(hour).x)
	else:
		var light: Color = Color(0.82, 0.86, 0.94)
		match weather:
			"clear":
				light = Color.WHITE
			"heatwave":
				light = Color(1.09, 0.96, 0.78)
			"downpour", "blizzard":
				light = Color(0.67, 0.73, 0.84)
		ambient.color = sky.lerp(sky * light, day)
	_night = 0.0 if indoors else 1.0 - day
	_rain.update_sky(weather, indoors)
	_motes.visible = not indoors and season < 2 and weather in ["clear", "overcast", "heatwave"]
	_motes.night = _night
	_motes.queue_redraw()
	_panes.set_shader_parameter("night", _night)
	_shade.set_shader_parameter("projection", sun_projection(hour))
	_sun_shadows.self_modulate.a = day * (0.34 if weather in ["clear", "heatwave"] else 0.12)
	_sun_shadows.visible = day > 0.0
	_refresh_lamps()
	set_process(_night > 0.0 and DisplayServer.get_name() != "headless")

## Offset per pixel above the ground. Long westward shadows shorten towards noon.
static func sun_projection(hour: float) -> Vector2:
	var angle: float = clampf((hour - 6.0) / 14.0, 0.0, 1.0) * PI
	return Vector2(-0.88 * cos(angle), 0.28 + 0.25 * (1.0 - sin(angle)))

func _process(delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed >= LAMP_STEP:
		_elapsed = 0.0
		_refresh_lamps()

func _refresh_lamps() -> void:
	for i: int in range(_lamps.size()):
		var light := _lamps[i]
		light.enabled = _night > 0.0
		var flutter: float = 0.045 * sin(_time * 4.7 + i) + 0.025 * sin(_time * 9.1 + i * 7)
		light.energy = _night * (1.04 + flutter)

## Pixel-stepped radial light centred on a real fixture or window.
func lamp(foot: Vector2, radius: float) -> void:
	var light := PointLight2D.new()
	light.name = "Lantern%d" % _lamps.size()
	light.position = foot
	light.texture = lamp_texture(roundi(radius * 2.0))
	light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	light.color = Color(1.0, 0.63, 0.28)
	light.enabled = _night > 0.0
	light.energy = _night
	add_child(light)
	_lamps.append(light)

## Indoor and outdoor light sources share native-size stepped textures.
func lamp_texture(diameter: int) -> Texture2D:
	if not _cookies.has(diameter):
		_cookies[diameter] = pixel_falloff(Vector2i.ONE * diameter, 5)
	return _cookies[diameter]

func paint_shadows(trees: TileMapLayer, fences: TileMapLayer,
		props: Array[TileMapLayer]) -> void:
	_tile_effects(trees)
	for layer: TileMapLayer in props:
		_tile_effects(layer)
	for cell: Vector2i in fences.get_used_cells():
		contact(to_local(fences.to_global(fences.map_to_local(cell))) + Vector2(0, 4), Vector2(7, 3))

func _tile_effects(layer: TileMapLayer) -> void:
	var mask := preload("res://game/world/region/effects/tile_shadows.gd").new()
	var has_kind := layer.tile_set.get_custom_data_layer_by_name("kind") >= 0
	mask.layer = layer
	mask.material = _shade
	_sun_shadows.add_child(mask)
	for cell: Vector2i in layer.get_used_cells():
		var data := layer.get_cell_tile_data(cell)
		if data == null:
			continue
		var anchor := Vector2(data.get_custom_data("anchor"))
		var foot := to_local(layer.to_global(layer.map_to_local(cell) + anchor))
		if has_kind:
			match data.get_custom_data("kind"):
				"furnace": lamp(foot - Vector2(0, 5), 38.0)
				"lantern": lamp(foot - Vector2(0, 15), 48.0)
		if data.get_collision_polygons_count(0) == 0:
			continue
		var points := data.get_collision_polygon_points(0, 0)
		var footprint := Rect2(points[0], Vector2.ZERO)
		for point: Vector2 in points:
			footprint = footprint.expand(point)
		contact(foot, footprint.size)

func windmill(mill: AnimatedSprite2D) -> void:
	contact(to_local(mill.global_position), Vector2(36, 16))
	var shadow := AnimatedSprite2D.new()
	shadow.sprite_frames = mill.sprite_frames
	shadow.centered = false
	shadow.offset = mill.offset
	shadow.position = to_local(mill.global_position)
	shadow.material = _shade
	_sun_shadows.add_child(shadow)
	shadow.play()
	RenderingServer.canvas_item_set_custom_rect(shadow.get_canvas_item(), true,
		Rect2(-150, -8, 300, 112))

func windows(house: Sprite2D) -> void:
	var glow := _silhouette(house)
	glow.material = _panes
	house.add_child(glow)
	lamp(to_local(house.global_position) + Vector2(0, -6), 52.0)

## The projection pivots at the sprite foot, never at the centre of its atlas cell.
func cast(item: Sprite2D, footprint: Vector2) -> void:
	contact(to_local(item.global_position), footprint)
	var shadow := _silhouette(item)
	shadow.material = _shade
	shadow.position = to_local(item.global_position)
	_sun_shadows.add_child(shadow)
	# Keep long projections visible even when the source has left the camera.
	var extent := shadow.region_rect.size
	RenderingServer.canvas_item_set_custom_rect(shadow.get_canvas_item(), true,
		Rect2(-extent.x * 0.5 - extent.y, -8, extent.x + extent.y * 2, extent.y + 16))

func _silhouette(source: Sprite2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = source.texture
	sprite.region_enabled = true
	sprite.region_rect = source.region_rect
	sprite.offset = source.offset
	sprite.flip_h = source.flip_h
	return sprite

## Bake the static contact patches into a single canvas draw list during region assembly.
func contact(foot: Vector2, footprint: Vector2) -> void:
	var half := (footprint * Vector2(0.69, 0.6) + Vector2(4, 3)).ceil()
	_contacts.append(Rect2(foot - half - Vector2(0, floorf(footprint.y * 0.25)), half * 2))
	queue_redraw()

func _draw() -> void:
	for patch: Rect2 in _contacts:
		var texture := _contact_texture(Vector2i(patch.size))
		draw_texture(texture, patch.position.round(), Color(0.08, 0.065, 0.16, 0.46))

func _contact_texture(size: Vector2i) -> Texture2D:
	if not _occlusion.has(size):
		_occlusion[size] = pixel_falloff(size, 5)
	return _occlusion[size]

func actor_contact(actor: Node2D) -> void:
	var shade := Sprite2D.new()
	shade.name = "ContactShade"
	shade.texture = _contact_texture(Vector2i(12, 6))
	shade.position.y = 2
	shade.modulate = Color(0.055, 0.04, 0.08, 0.78)
	shade.z_index = -1
	actor.add_child(shade)

static func pixel_falloff(size: Vector2i, steps: int) -> Texture2D:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in range(size.y):
		for x: int in range(size.x):
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(size)
			var radius: float = uv.distance_to(Vector2(0.5, 0.5)) * 2.0
			var weight: float = 1.0 - smoothstep(0.0, 1.0, radius)
			var intensity: float = roundf(weight * steps) / steps
			image.set_pixel(x, y, Color(1, 1, 1, intensity))
	return ImageTexture.create_from_image(image)
