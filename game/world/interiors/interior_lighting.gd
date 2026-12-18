class_name InteriorLighting
extends Node2D

## One room's window projections and firelight. Only the player's current room ticks.
const FIRELIGHT: Texture2D = preload("res://assets/art/tilesets/towns/firelight.png")
const SUNBEAM: Shader = preload("res://game/world/interiors/sunbeam.gdshader")
const STEP := 1.0 / 12.0
# Row order in firelight.png. An unlit taper shares its brass holder with the candle.
enum Source { CANDLE, LANTERN, HEARTH, GRATE, OVEN, UNLIT }
const DIAMETERS: Array[int] = [76, 88, 98, 80, 68]
const ENERGY: Array[float] = [0.83, 0.74, 1.08, 0.80, 0.68]

class Fixture:
	var sprite: Sprite2D
	var light: PointLight2D
	var source: Source
	var phase: int
	var strength: float

var _fixtures: Array[Fixture] = []
var _windows: Array[Vector2i] = []
var _beams: Array[ColorRect] = []
var _daylight: float = 0.0
var _time: float = 0.0
var _elapsed: float = 0.0
var _emission := CanvasItemMaterial.new()

func _init() -> void:
	name = "InteriorLighting"
	z_index = -5
	_emission.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	deactivate()

func setup(plan: Dictionary) -> void:
	var floor_area: Rect2i = plan.floor
	var bounds := Rect2i(floor_area.position * 8, floor_area.size * 8)
	var walls := TownInteriorLayout.partition_rects(plan)
	for window: Array in plan.windows:
		var sill := Vector2i(window[0], bounds.position.y - 8)
		_windows.append(sill)
		# At the lowest sun angle a shaft travels under 40 px sideways.
		var reach := Rect2i(sill - Vector2i(44, 0), Vector2i(88, 56))
		var clip := _window_bounds(bounds, walls, sill.x).intersection(reach)
		if clip.has_area():
			_beam(sill, clip, false)
			_beam(sill, clip, true)

# Each rear window lights its own bay. A cross-wall stops the pool at its near edge.
static func _window_bounds(floor_area: Rect2i, walls: Array[Rect2], x: int) -> Rect2i:
	var left: int = floor_area.position.x
	var right: int = floor_area.end.x
	var bottom: int = floor_area.end.y
	for wall: Rect2 in walls:
		if wall.size.x == 5 and wall.position.y == floor_area.position.y:
			if wall.get_center().x < x:
				left = maxi(left, int(wall.end.x))
			else:
				right = mini(right, int(wall.position.x))
		elif wall.size.x > 5 and x >= wall.position.x and x < wall.end.x:
			bottom = mini(bottom, int(wall.position.y))
	var top: int = floor_area.position.y - 8
	return Rect2i(left, top, right - left, bottom - top)

func _beam(sill: Vector2i, clip: Rect2i, air: bool) -> void:
	var panel := ColorRect.new()
	panel.name = "SunDust" if air else "WindowLight"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = clip.position
	panel.size = clip.size
	# The pane pattern falls below furniture. Only a faint shaft crosses the occupants.
	panel.z_index = 6 if air else 0
	var shader := ShaderMaterial.new()
	shader.shader = SUNBEAM
	shader.set_shader_parameter("extent", Vector2(clip.size))
	shader.set_shader_parameter("origin", Vector2(sill - clip.position))
	shader.set_shader_parameter("air", air)
	panel.material = shader
	add_child(panel)
	_beams.append(panel)

## Flames inherit the sorting of the fixture. Their light centres never move off-grid.
func fixture(parent: Sprite2D, offset: Vector2i, source: Source) -> void:
	var fire := Fixture.new()
	fire.source = source
	fire.phase = absi(hash(Vector2i(parent.position) + offset)) % 127
	fire.sprite = Sprite2D.new()
	fire.sprite.texture = FIRELIGHT
	fire.sprite.hframes = 8
	fire.sprite.vframes = 6
	fire.sprite.position = offset
	fire.sprite.material = _emission
	fire.sprite.hide()
	parent.add_child(fire.sprite)
	fire.light = PointLight2D.new()
	fire.light.position = parent.position + Vector2(offset)
	fire.light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fire.light.color = Color(1.0, 0.68, 0.32) if source <= Source.LANTERN else Color(1.0, 0.51, 0.17)
	add_child(fire.light)
	_fixtures.append(fire)

func deactivate() -> void:
	hide()
	set_process(false)
	for fire: Fixture in _fixtures:
		fire.sprite.hide()

func illuminate(sky: RegionAtmosphere, day: float, slope: float) -> void:
	show()
	_daylight = day
	for panel: ColorRect in _beams:
		panel.visible = day > 0.0
		var shader: ShaderMaterial = panel.material
		shader.set_shader_parameter("daylight", day)
		shader.set_shader_parameter("slope", slope)
	for fire: Fixture in _fixtures:
		if fire.light.texture == null:
			fire.light.texture = sky.lamp_texture(DIAMETERS[fire.source])
		# Work fires stay lit through the day. Table candles and sconces are lit at dusk.
		var power: float = 1.0 - smoothstep(0.0, 0.82, day)
		if fire.source >= Source.HEARTH:
			power = lerpf(1.0, 0.15, day)
		fire.strength = ENERGY[fire.source] * power
		fire.light.enabled = fire.strength > 0.0
		fire.sprite.show()
	_refresh()
	queue_redraw()
	set_process(DisplayServer.get_name() != "headless")

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < STEP:
		return
	var remainder := fmod(_elapsed, STEP)
	_time += _elapsed - remainder
	_elapsed = remainder
	_refresh()

func _refresh() -> void:
	for fire: Fixture in _fixtures:
		var phase: float = _time * (0.9 + (fire.phase % 7) * 0.035) + fire.phase
		var sway: float = 0.075 * sin(phase * 3.9) + 0.045 * sin(phase * 9.7)
		var frame: int = floori(phase * 9.0) % 8
		fire.light.energy = fire.strength * (1.0 + sway)
		var row: int = fire.source
		if fire.source == Source.CANDLE and not fire.light.enabled:
			row = Source.UNLIT
		fire.sprite.frame_coords = Vector2i(frame, row)
		if fire.source == Source.LANTERN:
			fire.sprite.modulate.a = 1.0 - _daylight
	if _daylight > 0.0:
		for panel: ColorRect in _beams:
			var shader: ShaderMaterial = panel.material
			shader.set_shader_parameter("drift_time", _time)

func _draw() -> void:
	# Tint only the exposed glass. The top and bottom corners of the left pane
	# sit behind a fold in the curtain, and the original glints show through at noon.
	var glass := Color("354f87").lerp(Color("fff3b3", 0.36), _daylight)
	var reflection := Color("8ba3db").lerp(Color("fffbe5"), _daylight)
	for sill: Vector2i in _windows:
		for x: int in [-5, 0]:
			for y: int in [-9, -4]:
				var pos := sill + Vector2i(x, y)
				draw_rect(Rect2i(pos + Vector2i.RIGHT, Vector2i(3, 4)), glass)
				var inset: int = 2 if x == -5 and y == -9 else 0
				var end: int = 3 if x == -5 and y == -4 else 4
				draw_rect(Rect2i(pos.x, pos.y + inset, 1, end - inset), glass)
				draw_rect(Rect2i(pos + Vector2i(2, 0), Vector2i.ONE), reflection)
				draw_rect(Rect2i(pos + Vector2i(1, 1), Vector2i.ONE), reflection)
