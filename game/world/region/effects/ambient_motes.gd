@tool
class_name AmbientMotes
extends Node2D

## Only draw the patches inside the camera. Patch coordinates keep the motes in
## world space, including across camera pans, teleports and the editor preview.
const PATCH := 64
const STEP := 1.0 / 16.0
var layout: RegionLayout
var night: float = 0.0
var _time: float = 0.0
var _elapsed: float = 0.0

func _ready() -> void:
	z_index = 3
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	set_process(DisplayServer.get_name() != "headless")

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= STEP and is_visible_in_tree():
		_time += _elapsed
		_elapsed = 0.0
		queue_redraw()

func _draw() -> void:
	var visible_rect := get_canvas_transform().affine_inverse() * get_viewport_rect()
	var area := visible_rect.grow(PATCH).intersection(
		Rect2(RegionLayout.BOUNDS.position * 8, RegionLayout.BOUNDS.size * 8))
	for y: int in range(floori(area.position.y / PATCH), ceili(area.end.y / PATCH)):
		for x: int in range(floori(area.position.x / PATCH), ceili(area.end.x / PATCH)):
			var patch := Vector2(x, y) * PATCH
			if night < 1.0:
				_pollen(patch, absi(hash(Vector2i(x, y))))
			if night > 0.0:
				_fireflies(patch, absi(hash(Vector2i(y, x))))

func _pollen(patch: Vector2, variation: int) -> void:
	var age: float = fposmod(_time * 0.085 + float(variation % 127) / 127.0, 1.0)
	var phase: float = float(variation % 41)
	var sway: float = sin(_time * 1.68 - patch.dot(Vector2(0.029, 0.014)))
	var pos := patch + Vector2(age * PATCH + sway * 2.0,
		variation % PATCH + sin(_time + phase) * 3.0 - age * 13.0)
	var alpha: float = sin(age * PI) * (1.0 - night) * 0.78
	draw_rect(Rect2(pos.round(), Vector2.ONE), Color(1.0, 0.94, 0.67, alpha))

func _fireflies(patch: Vector2, variation: int) -> void:
	var origin := patch + Vector2(variation % 56, (variation >> 8) % 56)
	var cell := Vector2i((origin / 8.0).floor())
	var bank := layout != null and layout.water_distance(cell, 7) < 7
	if not bank and variation % 3 == 0:
		return
	for i: int in range(3 if bank else 2):
		var phase: float = float(variation % 113) + 2.4 * i
		var cycle: float = _time * (1.4 + 0.18 * i) + phase
		var pulse: float = smoothstep(-0.15, 0.96, sin(cycle)) * night
		if pulse < 0.03:
			continue
		var drift := Vector2(sin(cycle * 0.47) * 10.0, cos(cycle * 0.83) * 5.0)
		var pos := (origin + drift + Vector2(i * 9, sin(phase) * 6)).round()
		var haze := Color(0.83, 1.0, 0.24, pulse * 0.08)
		draw_rect(Rect2(pos - Vector2(2, 1), Vector2(5, 3)), haze)
		draw_rect(Rect2(pos - Vector2(1, 2), Vector2(3, 5)), haze)
		draw_rect(Rect2(pos, Vector2.ONE), Color(1.0, 1.0, 0.53, pulse))
