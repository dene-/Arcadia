extends AudioMix

## Presentation only. Muting or removing this node must never change perception or saves.
var area := Soundscape.new()
var life: TownLife
var music := ""
var score := ExplorationScore.new()
var _theme := ""
var _travel := 0.0
var _candidate := ""
var _dwell := 0.0
var _elapsed := 0.0
var _danger := 0.0
var _pursuit := 0.0
var _battle := 0.0
var _burial := 0.0
var _wildlife := 5.0
var _clock := -1
var _last_weather := ""
var _critical := false
var _actors: Dictionary[int, ActorAudio] = {}
var _dialog: Node

func _ready() -> void:
	super()
	life = get_parent().get_node_or_null("TownLife")
	area.buildings = get_parent().get_node_or_null("Buildings")
	if area.buildings != null:
		area.buildings.door_crossed.connect(_door)
	add_child(preload("res://game/audio/audio_settings.gd").new())
	_dialog = get_node("/root/DialogManager")
	_dialog.dialog_started.connect(_dialog_started)
	_dialog.dialog_advanced.connect(_page)
	_dialog.dialog_finished.connect(_dialog_finished)
	get_node("/root/WorldEvents").occurred.connect(_event)
	listener.health_changed.connect(_health)
	get_tree().node_added.connect(_added)
	for actor: BaseActor in get_tree().get_nodes_in_group(&"actors"):
		if get_parent().get_parent().is_ancestor_of(actor):
			_bind(actor)
	_update_mix(0.0)

func _bind(actor: BaseActor) -> void:
	var id := actor.get_instance_id()
	if _actors.has(id):
		return
	var sound := ActorAudio.new()
	add_child(sound)
	_actors[id] = sound
	sound.bind(actor, self, area)
	actor.tree_exiting.connect(func() -> void: _actors.erase(id))

func _added(node: Node) -> void:
	if node is DroppedItem or node is BaseActor:
		_spawn.call_deferred(weakref(node))

func _spawn(reference: WeakRef) -> void:
	var node := reference.get_ref() as Node2D
	if node == null or not get_parent().get_parent().is_ancestor_of(node):
		return
	if node is DroppedItem:
		at("stack" if node.count > 1 else "drop", node.global_position, &"World", -12)
	elif node is BaseActor:
		_bind(node)

func _dialog_started(_source: Node, _text: String) -> void:
	ui("select", -18)

func _dialog_finished(_source: Node) -> void:
	ui("cancel", -18)

func _page(_index: int) -> void:
	ui("page", -17)

func _door(actor: BaseActor, previous: StringName, point: Vector2) -> void:
	if actor == listener:
		play("door", listener, &"World", -10)
		_burial = 0
		_battle = 0
		_danger = 0
		_update_mix(0)
	elif previous == listener.world_space:
		at("door", point, &"World", -19)
	else:
		play("door", actor, &"World", -19)

func _health(current: int, maximum: int) -> void:
	var low := current > 0 and current * 4 <= maximum
	if low and not _critical:
		play("pulse", listener, &"Combat", -8)
	elif _critical and current > 0 and not low:
		ui("notice", -22)
	_critical = low

func _event(event: WorldEvent) -> void:
	if not audible(event.subject):
		return
	var sound: ActorAudio = _actors.get(event.subject.get_instance_id())
	if sound == null:
		return
	if event.kind == &"actor_spoke":
		sound.speak(event.facts.text)
	elif event.kind in [&"actor_hurt", &"actor_died"]:
		var killed := event.kind == &"actor_died"
		var charged := event.instigator == listener and listener.state_machine.is_in_state(&"charge_attack")
		play("heavy" if charged or killed else "hit", event.subject, &"Combat", -7)
		play("die" if killed else "hurt", event.subject, &"Voices", -10, sound.pitch)
		if sound.npc != null:
			play("blood", event.subject, &"Combat", -19)
		_battle = 4.5

func _recovery(event: StringName, npc: BaseNpc) -> void:
	if not audible(npc):
		return
	match event:
		&"reported": play("notice", npc, &"World", -18)
		&"preparing": play("cloth", npc, &"World", -14)
		&"picked_up": play("effort", npc, &"Voices", -15)
		&"dropped": play("body", npc, &"World", -12)
		&"buried":
			play("dig", npc, &"World", -14)
			play("bell", npc, &"World", -17)
			_burial = 31.0

func _guard(guard: BaseNpc, status: String) -> void:
	if not audible(guard):
		return
	if status == "surrendered":
		ui("confirm")
		_battle = 0
		_danger = 0
	else:
		play("latch", guard, &"Combat", -9)
		_danger = 4
		if status == "combat":
			_battle = 4

func _sale(seller: BaseNpc, stall: int) -> void:
	play("coin", seller, &"World", -15)
	play(["crunch", "splash", "bag"][stall], seller, &"World", -21)

func _process(delta: float) -> void:
	super(delta)
	_elapsed += delta
	if _elapsed >= 0.15:
		_update_mix(_elapsed)
		_elapsed = 0

func _update_mix(delta: float) -> void:
	_battle = maxf(0, _battle - delta)
	_danger = maxf(0, _danger - delta)
	_burial = maxf(0, _burial - delta)
	if life != null:
		var save := life.save_game
		area.sky = save.life.climate_at(save.region_seed, save.life.minute)
		if life.watch != null and not life.watch.enforcement_changed.is_connected(_guard):
			life.watch.enforcement_changed.connect(_guard)
			life.funerals.recovery_changed.connect(_recovery)
			life.market.sale_completed.connect(_sale)
		var hour := posmod(floori(save.life.minute / 60), 24)
		if _clock != hour and _clock >= 0 and hour in [6, 12, 18] \
				and listener.world_space == &"outdoors":
			at("bell", RegionLayout.TOWN_PLACES.square, &"World", -19)
		_clock = hour
	var chase := false
	var vendors := false
	area.crowd = 0
	for sound: ActorAudio in _actors.values():
		var npc := sound.npc
		if npc == null or not audible(npc) or npc.health <= 0:
			continue
		sound.sample(life, delta)
		vendors = vendors or sound.selling
		if sound.pursuing:
			chase = true
			_danger = 2.2
			if npc.state_machine.is_in_state(&"attack"):
				_battle = 4.5
		elif not sound.monster.is_empty():
			if npc.global_position.distance_to(listener.global_position) < 98:
				_danger = 1.5
		elif not npc.is_sleeping() and npc.global_position.distance_to(listener.global_position) < 92:
			area.crowd += 1
	_pursuit = _pursuit + delta if chase else 0.0
	if area.trading != vendors and listener.world_space == &"outdoors":
		at("bag", RegionLayout.TOWN_PLACES.market, &"World", -17)
	area.trading = vendors
	var point := listener.global_position
	var space := listener.world_space
	var wanted := area.ambience(point, space)
	if _last_weather != area.sky.weather and space == &"outdoors" \
			and _last_weather in ["rain", "downpour"] and not wanted.has("pour") and not wanted.has("rain"):
		play("splash", listener, &"Weather", -22)
	_last_weather = area.sky.weather
	if listener.state_machine.is_in_state(&"charge_loop"):
		wanted.charge = -18
	if space == &"outdoors":
		_exterior(delta, point, wanted)
	var next := area.theme(point, space)
	if listener.health <= 0:
		next = "fallen"
	elif _battle > 0:
		next = "battle"
	elif _danger > 0:
		next = "hunt" if _pursuit > 2.5 else "danger"
	elif _burial > 0:
		next = "farewell"
	if next != _candidate:
		_candidate = next
		_dwell = 0
	_dwell += delta
	if _theme.is_empty() or _dwell >= 1.25 or next in ["battle", "fallen", "danger", "hunt", "farewell"]:
		_theme = next
	var talking: bool = _dialog.is_dialog_open()
	if listener.get_real_velocity().length_squared() > 9:
		_travel = 3.0
	else:
		_travel = maxf(0, _travel - delta)
	var busy: bool = talking or area.sky.weather in ["blizzard", "downpour"]
	music = score.advance(_theme, delta, _travel > 0, busy)
	layers(wanted, music, talking)

func _exterior(delta: float, point: Vector2, wanted: Dictionary) -> void:
	var cell := Vector2i((point / 8).floor())
	if wanted.has("water"):
		var river_x := (area.layout.river_left_at(cell.y) + 4) * 8.0
		_pan(&"water", river_x - point.x)
	if wanted.has("mill"):
		_pan(&"mill", Soundscape.MILL.x - point.x)
	_wildlife -= delta
	if _wildlife > 0 or _danger > 0 or _battle > 0:
		return
	_wildlife = random.randf_range(6, 18)
	if area.sky.weather in ["blizzard", "downpour"] or _dialog.is_dialog_open():
		return
	var cue := "owl" if area.sky.night else "song"
	if wanted.has("bog") and area.sky.season != "winter":
		cue = "frog"
	elif RegionTown.CEMETERY.has_point(cell):
		cue = "crow"
	elif area.sky.season == "winter" or random.randf() < .24:
		cue = "twig"
	elif _clock in [5, 6, 7] and not area.sky.night:
		_wildlife *= .55
	var origin := point + Vector2.from_angle(random.randf()*TAU)*random.randf_range(38, 134)
	if cue in ["song", "owl"]:
		# Anchor a call to a nearby treetop when the generated forest is in range.
		var best := 48.0 * 48.0
		var perch := origin
		for tree: Dictionary in RegionLayout.SCENERY.trees:
			var spot := Vector2(tree.cell * 8)
			var distance := spot.distance_squared_to(origin)
			if distance < best:
				best = distance
				perch = spot
		origin = perch
	at(cue, origin, &"World", random.randf_range(-21, -15))

func _pan(bus: StringName, offset: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	var effect := AudioServer.get_bus_effect(index, 0) as AudioEffectPanner
	effect.pan = clampf(offset / 140.0, -0.65, 0.65)
