extends Node2D

## A chest and its local puzzle share state. Only the collected reward persists.
signal message(text: String)
const PIECES := BasePlayer.SHARDS_PER_HEART
const CHIMES: Array[Vector2i] = [Vector2i(-5, 1), Vector2i(0, -4), Vector2i(5, 1)]
var key: StringName
var saves: NpcSaveCoordinator
var chest: Point
var stones: Array[Point] = []
var progress := 0
var remaining := 0
var descending := false

class Point extends Area2D:
	signal used(player: BasePlayer, point: Point)
	var marks := 0
	var falling := false
	var lit := false
	var opened := false
	var locked := false

	func _ready() -> void:
		collision_layer = 0
		collision_mask = ActorFootprint.ACTORS
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 11
		shape.shape = circle
		add_child(shape)
		add_to_group(&"interactables")

	func get_interaction_area() -> Area2D:
		return self

	func get_interaction_prompt() -> String:
		if marks > 0:
			return "Ring high to low" if falling else "Ring low to high"
		return "Open chest"

	func can_interact(actor: Node2D) -> bool:
		return visible and not opened and not lit and actor is BasePlayer \
			and actor.world_space == &"outdoors" and actor.health > 0 and not actor.is_input_blocked()

	func interact(actor: Node2D) -> void:
		if can_interact(actor) and overlaps_body(actor):
			used.emit(actor, self)

	func _draw() -> void:
		var ink := Color("261d31")
		var gold := Color("ffc458")
		draw_rect(Rect2(-7, -2, 14, 3), Color(0.08, 0.06, 0.12, 0.35))
		if marks > 0:
			var glow := Color("ff8d78") if falling else gold
			if lit:
				glow = Color("78ffdb")
			draw_rect(Rect2(-4, -12, 9, 12), ink)
			draw_rect(Rect2(-3, -14, 7, 3), ink)
			draw_rect(Rect2(-3, -11, 7, 10), Color("465166"))
			draw_rect(Rect2(-2, -13, 5, 2), Color("8991a0"))
			draw_rect(Rect2(-3, -11, 1, 9), Color("778392"))
			for i: int in marks:
				draw_rect(Rect2(1 - marks + i * 2, -9, 1, 4), glow)
			if lit:
				draw_rect(Rect2(-3, -3, 7, 1), glow)
				draw_rect(Rect2(-1, -18, 3, 3), glow)
			return
		var trim := Color("a49ab4") if locked or opened else gold
		draw_rect(Rect2(-7, -9, 14, 9), ink)
		draw_rect(Rect2(-6, -10, 12, 2), ink)
		draw_rect(Rect2(-6, -8, 12, 7), Color("893c2e"))
		draw_rect(Rect2(-5, -9, 10, 2), Color("df783d"))
		for x: int in [-5, 4]:
			draw_rect(Rect2(x, -9, 1, 8), trim)
		draw_rect(Rect2(-6, -6, 12, 1), ink)
		if opened:
			draw_rect(Rect2(-6, -8, 12, 5), ink)
			draw_rect(Rect2(-6, -3, 12, 1), trim)
		else:
			draw_rect(Rect2(-2, -7, 4, 4), trim)
			draw_rect(Rect2(-1, -6, 2, 2), ink)
			if locked:
				draw_line(Vector2(-5, -8), Vector2(5, -2), trim)
				draw_line(Vector2(5, -8), Vector2(-5, -2), trim)
			else:
				draw_rect(Rect2(3, -14, 5, 1), gold)
				draw_rect(Rect2(5, -16, 1, 5), Color("fff7bb"))

func build(id: StringName, mode: StringName, coordinator: NpcSaveCoordinator,
		guards: Array[BaseNpc]) -> void:
	key = id
	saves = coordinator
	chest = _point(Vector2i.ZERO, 0)
	chest.opened = String(id) in saves.save_game.treasures
	if mode == &"guard" and not chest.opened:
		remaining = guards.size()
		chest.locked = remaining > 0
		for guard: BaseNpc in guards:
			guard.died.connect(_guard_fell, CONNECT_ONE_SHOT)
	elif mode == &"chime":
		descending = id in [&"dawn", &"clover", &"hollow"]
		chest.visible = chest.opened
		for index: int in CHIMES.size():
			var rank := (index + absi(hash(String(id))) % 3) % 3 + 1
			var stone := _point(CHIMES[index], rank)
			stone.falling = descending
			stone.lit = chest.opened
			stones.append(stone)

func _point(offset: Vector2i, rank: int) -> Point:
	var point := Point.new()
	point.position = Vector2(offset * 8)
	point.marks = rank
	point.used.connect(_use)
	add_child(point)
	return point

func _guard_fell() -> void:
	remaining -= 1
	if remaining == 0:
		chest.locked = false
		chest.queue_redraw()
		message.emit("The chest chains fell away")

func _use(player: BasePlayer, point: Point) -> void:
	if point.marks > 0:
		_ring(point)
		return
	if chest.locked:
		message.emit("Defeat the guards left here (%d)" % remaining)
		return
	var found := saves.save_game.treasures
	if not chest.visible or String(key) in found:
		return
	found.append(String(key))
	if not saves.flush(&"wilderness_treasure"):
		found.pop_back()
		message.emit("Could not save. Try again.")
		return
	chest.opened = true
	chest.queue_redraw()
	player.apply_heart_shards(found.size())
	get_tree().call_group(&"audio_mix", &"ui", "confirm")
	if found.size() % PIECES == 0:
		message.emit("Heart full! +1 max health")
	else:
		message.emit("Heart shard %d/%d   + Heal" % [found.size() % PIECES, PIECES])

func _ring(point: Point) -> void:
	if point.lit:
		return
	var expected := stones.size() - progress if descending else progress + 1
	if point.marks != expected:
		progress = 0
		for stone: Point in stones:
			stone.lit = false
			stone.queue_redraw()
		get_tree().call_group(&"audio_mix", &"ui", "cancel")
		message.emit("Start at three marks" if descending else "Start at one mark")
		return
	progress += 1
	point.lit = true
	point.queue_redraw()
	chest.visible = progress == stones.size()
	get_tree().call_group(&"audio_mix", &"ui", "confirm" if chest.visible else "select")
	message.emit("A chest rises!" if chest.visible else "Stone %d of 3" % progress)
