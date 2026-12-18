class_name ResidentProps
extends Node2D

## Hand-held details in native pixels. The activity task decides when work has begun.
const INK := Color("321f23")
const OAK := Color("965032")
const LIGHT := Color("f6c477")
const PAPER := Color("ffe4ac")
const STEEL := Color("a6c5cc")
var climate: Dictionary = {}
var _npc: BaseNpc
var _brain: NpcBrain
var _job: String
var _tick: int
var _elapsed: float = 0.0

func setup(npc: BaseNpc, brain: NpcBrain, job: String, id: String) -> void:
	_npc = npc
	_brain = brain
	_job = job
	_tick = hash(id) % 48
	name = "ActivityProps"

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 0.14:
		_elapsed = fmod(_elapsed, 0.14)
		_tick = (_tick + 1) % 48
		queue_redraw()

func _draw() -> void:
	if _npc.is_sleeping() or not _npc.can_follow_routine() or not is_instance_valid(_brain):
		return
	if _npc.world_space == &"outdoors":
		if climate.get("temperature", 20) < 6:
			_box(-3, -1, 6, 1, Color("992e35"))
			_box(1, 0, 1, 2, Color("c74c38"))
		if climate.get("night", false) and _npc.daily_routine.has_route(_npc.global_position):
			_box(-6, -1, 3, 5, INK)
			_box(-5, 0, 1, 2, Color("ffdb68"))
			_box(-6, 1, 3, 1, Color("ffa038"))
			return
	var task := _brain.controller.current as NpcRoutineTask
	if task == null:
		return
	draw_set_transform(Vector2.ZERO, 0, Vector2(-1 if _npc.animated_sprite.flip_h else 1, 1))
	var beat: int = _tick % 8
	var bob: int = 1 if beat in [2, 3, 6, 7] else 0
	if task.phase == NpcRoutineTask.PHASE_TRAVEL and task.params.activity in ["provision", "practice"]:
		_basket(bob)
		return
	if task.confirmed_engagement() == &"work" and String(task.params.place).begins_with("stall:"):
		_box(-4, 1 + bob, 3, 2, LIGHT)
		return
	match task.confirmed_engagement():
		&"school", &"indoors":
			_book(beat)
		&"meal":
			var y: int = -2 if beat in [2, 3, 4] else 0
			_box(-4, y, 4, 3, INK)
			_box(-4, y, 4, 1, PAPER)
			_box(-3, y + 1, 2, 1, OAK)
		&"practice", &"provision":
			_basket(0)
		&"work":
			match _job:
				"farmer", "farmhand", "herb gatherer":
					var low: int = 2 if beat in [3, 4, 5] else 0
					_box(-5, -4 + low, 1, 6, OAK)
					_box(-6, 1 + low, 3, 2, INK)
					_box(-6, 1 + low, 2, 1, STEEL)
					if beat == 5:
						_box(-7, 1, 1, 1, LIGHT)
				"fisher":
					for i: int in 6:
						_box(-3 - i, -i - bob, 1, 2, OAK)
					_box(-8, -4 - bob, 1, 8, Color("a7c7ba9c"))
					_box(-8, 4 - bob, 1, 1, Color("ff7040"))
				"teacher", "bookkeeper":
					_book(beat)
				"tailor", "weaver", "leatherworker":
					_box(-4, 0, 5, 3, INK)
					_box(-3, 0, 3, 2, Color("c55765"))
					_box(-4 + beat % 3, -1 + bob, 1, 2, PAPER)
				"delivery worker", "miller", "baker":
					_basket(bob)

func _book(beat: int) -> void:
	_box(-4, 0, 6, 3, INK)
	_box(-4, 0, 3, 2, PAPER)
	_box(0, 0, 2, 2, LIGHT)
	if beat == 2:
		_box(-2, -1, 2, 2, PAPER)

func _basket(bob: int) -> void:
	_box(-6, bob, 5, 4, INK)
	_box(-5, 1 + bob, 3, 2, OAK)
	_box(-6, bob, 5, 1, LIGHT)
	_box(-5, bob - 1, 2, 1, Color("a5ba4a"))
	_box(-3, bob - 1, 1, 1, Color("ef7243"))

func _box(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)
