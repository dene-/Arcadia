@tool
class_name TownPrecipitation
extends Node2D

## Sparse world-anchored pixels, redrawn in discrete steps with no subpixel streaks.
var weather: String = "clear"
var _time: float = 0.0
var _tick: int = 0

func _ready() -> void:
	z_index = 5
	set_process(false)

func update_sky(next: String, indoors: bool) -> void:
	weather = next
	visible = not indoors and weather in ["rain", "snow", "downpour", "blizzard", "fog"]
	set_process(visible and DisplayServer.get_name() != "headless")
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	var step: int = floori(_time * 18.0)
	if _tick != step:
		_tick = step
		queue_redraw()

func _draw() -> void:
	var area: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	if weather == "fog":
		_draw_fog(area)
		return
	var snow: bool = weather in ["snow", "blizzard"]
	var spacing: int = 17 if weather in ["downpour", "blizzard"] else 32
	var step := Vector2i(0, _tick) if snow else Vector2i(-_tick * 2, _tick * 5)
	if weather == "blizzard":
		step = Vector2i(-3, 2) * _tick
	elif weather == "downpour":
		step = Vector2i(-3, 7) * _tick
	var origin := Vector2i(area.position.floor()) - step
	var start := Vector2i((Vector2(origin) / spacing).floor()) - Vector2i.ONE
	var end := Vector2i(((Vector2(origin) + area.size) / spacing).ceil()) + Vector2i.ONE
	for y: int in range(start.y, end.y):
		for x: int in range(start.x, end.x):
			var bits: int = hash(Vector2i(x, y))
			var offset := Vector2i(bits % spacing, (bits >> 8) % spacing)
			var pos := Vector2(Vector2i(x, y) * spacing + offset + step)
			if snow:
				pos.x += roundf(3.0 * sin((_tick + bits % 47) * 0.15))
				draw_rect(Rect2(pos, Vector2.ONE), Color("f5f8ffd0"))
			else:
				draw_rect(Rect2(pos, Vector2(1, 2)), Color("b0cfe870"))
				draw_rect(Rect2(pos + Vector2(-1, 2), Vector2.ONE), Color("d7edff9a"))

func _draw_fog(area: Rect2) -> void:
	draw_rect(area.grow(2.0), Color("c2d6dd45"))
	# A second, thinner layer drifts along the ground in shallow banks.
	for row: int in range(floori(area.position.y / 30.0) - 1, ceili(area.end.y / 30.0) + 1):
		var drift: int = floori(_time * (3 + posmod(row, 3))) + posmod(row * 71, 128)
		var left: int = floori((area.position.x - drift) / 128.0)
		for col: int in range(left, left + ceili(area.size.x / 128.0) + 2):
			var base := Vector2(col * 128 + drift, row * 30 + posmod(col * 17, 15))
			for band: int in 4:
				var inset: int = band * (band + 2)
				draw_rect(Rect2(base + Vector2(inset, band * 2),
					Vector2(98 - inset * 2, 16 - band * 4)), Color("e2edf00b"))
