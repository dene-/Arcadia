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
	visible = not indoors and weather in ["rain", "snow"]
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
	var snow: bool = weather == "snow"
	var step := Vector2i(0, _tick) if snow else Vector2i(-_tick * 2, _tick * 5)
	var origin := Vector2i(area.position.floor()) - step
	for y: int in range(floori(origin.y / 32.0) - 1, ceili((origin.y + area.size.y) / 32.0) + 1):
		for x: int in range(floori(origin.x / 32.0) - 1, ceili((origin.x + area.size.x) / 32.0) + 1):
			var bits: int = hash(Vector2i(x, y))
			var pos := Vector2(Vector2i(x * 32 + bits % 32, y * 32 + (bits >> 8) % 32) + step)
			if snow:
				pos.x += roundf(3.0 * sin((_tick + bits % 47) * 0.15))
				draw_rect(Rect2(pos, Vector2.ONE), Color("f5f8ffd0"))
			else:
				draw_rect(Rect2(pos, Vector2(1, 2)), Color("b0cfe870"))
				draw_rect(Rect2(pos + Vector2(-1, 2), Vector2.ONE), Color("d7edff9a"))
