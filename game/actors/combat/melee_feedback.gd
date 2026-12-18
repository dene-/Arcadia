extends Node2D

## Pixel-sized windup notches, blade trail and a short contact spark.
var direction := Vector2.RIGHT
var reach := 0.0
var charged := false
var hostile := false
var phase: StringName
var progress := 0.0
var _spark := 0.0
var _impact := Vector2.ZERO

func show_phase(next: StringName, fraction: float) -> void:
	phase = next
	progress = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func spark(target: Area2D) -> void:
	_impact = (target.global_position - global_position) * 0.8
	_spark = 0.105
	set_physics_process(true)
	queue_redraw()

func _ready() -> void:
	z_index = 2
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	_spark = maxf(0.0, _spark - delta)
	set_physics_process(_spark > 0.0)
	queue_redraw()

func _draw() -> void:
	var gold := Color("ffe28a")
	var edge := Color("ff7550") if hostile else Color("a6f4ff")
	if charged:
		edge = gold
	if phase == &"windup":
		# Sit above the health bar even when two actors overlap.
		var top := -18 + roundi(progress * 2)
		draw_rect(Rect2(-1, top, 3, 5), Color("452439"))
		draw_rect(Rect2(0, top, 1, 3), Color.WHITE if progress > 0.65 else gold)
		draw_rect(Rect2(0, top + 4, 1, 1), edge)
		var point := (direction * (6 + progress * 4)).round()
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), Color("722f35"))
		draw_rect(Rect2(point, Vector2.ONE), gold if progress > 0.55 else edge)
		for side: int in [-1, 1]:
			var wing := direction.rotated(side * 0.48) * 6
			draw_rect(Rect2(wing.round(), Vector2.ONE), edge)
	elif phase == &"swing":
		var sweep := 2.5 if charged else 1.95
		var head := lerpf(-sweep * 0.4, sweep * 0.6, progress)
		for i: int in 18:
			var t := float(i) / 17
			var angle := head - t * sweep * minf(0.3 + progress, 0.78)
			var point := (direction.rotated(angle) * (reach - 2 * t)).round()
			var color := Color.WHITE if i < 4 else edge
			color.a = (1.0 - t * 0.85) * (1.0 - progress * progress)
			draw_rect(Rect2(point, Vector2.ONE), color)
	elif phase == &"charge":
		if progress >= 1.0:
			draw_rect(Rect2(-2, -11, 5, 1), gold)
			draw_rect(Rect2(0, -13, 1, 5), gold)
			draw_rect(Rect2(0, -11, 1, 1), Color.WHITE)
		for i: int in 4:
			var ray := Vector2.RIGHT.rotated(i * PI / 2 + progress * PI)
			var point := (ray * (10.0 - 4.0 * progress)).round()
			draw_rect(Rect2(point, Vector2.ONE), gold)
	if _spark > 0:
		for i: int in 6:
			var ray := Vector2.RIGHT.rotated(i * TAU / 6 + 0.5)
			var point := (_impact + ray * (7.0 - _spark * 52.0)).round()
			draw_rect(Rect2(point, Vector2.ONE), Color.WHITE if _spark > 0.06 else gold)
