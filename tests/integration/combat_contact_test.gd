extends SceneTree

var _stage: Node2D
var _player: BasePlayer
var _enemy: BaseNpc
var _failures: Array[String] = []
var _swings: int = 0

func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty():
		Engine.physics_ticks_per_second = int(arguments[0])
	_run.call_deferred()

func _setup() -> void:
	_stage = Node2D.new()
	root.add_child(_stage)
	_player = load("res://game/actors/player/base_player.tscn").instantiate()
	_player.player_data = _player.player_data.duplicate()
	_player.player_data.max_health = 100
	_player.player_data.starting_facing = BaseActor.Facing.RIGHT
	_stage.add_child(_player)
	_enemy = load("res://game/actors/enemies/scenes/goblin.tscn").instantiate()
	_enemy.npc_data = _enemy.npc_data.duplicate()
	_enemy.npc_data.max_health = 100
	_enemy.npc_data.roam_radius = 0
	_enemy.npc_data.drop_table = null
	_enemy.npc_data.perception_enabled = false
	_enemy.position = Vector2(28, 0)
	_stage.add_child(_enemy)
	_swings = 0
	_enemy.state_changed.connect(func(state: StringName) -> void:
		if state == &"attack":
			_swings += 1)
	await physics_frame
	await physics_frame
	var navigation := TownNavigation.new()
	navigation.area = Rect2i(-20, -20, 120, 40)
	navigation.register("player", _player)
	navigation.register("enemy", _enemy)
	navigation.build(_stage.get_world_2d().direct_space_state)

func _cleanup() -> void:
	Input.action_release(&"player_attack")
	Input.action_release(&"player_right")
	Input.action_release(&"player_run")
	_stage.queue_free()
	await process_frame

func _wait_seconds(seconds: float) -> void:
	for frame: int in ceili(Engine.physics_ticks_per_second * seconds):
		await physics_frame

func _dummy(at: Vector2) -> void:
	await _setup()
	_enemy.npc_data.ai_enabled = false
	_enemy.clear_enforcement_target()
	_enemy.npc_data.hurt_knockback_speed = 0.0
	_enemy.state_machine.transition_to(&"idle", {}, true)
	_enemy.position = at
	await physics_frame

func _check_player_swings() -> void:
	for action: StringName in [&"player_left", &"player_up", &"player_down"]:
		var direction: Vector2 = {&"player_left": Vector2.LEFT, &"player_up": Vector2.UP,
			&"player_down": Vector2.DOWN}[action]
		await _dummy(direction * 13.0)
		Input.action_press(action)
		Input.action_press(&"player_attack")
		await physics_frame
		Input.action_release(action)
		Input.action_release(&"player_attack")
		await _wait_seconds(0.16)
		if _enemy.health != 100 - _player.player_data.attack_damage:
			_failures.append("Missed same-tick strike toward %s" % action)
		await _cleanup()

	await _dummy(Vector2(32, 0))
	Input.action_press(&"player_attack")
	await physics_frame
	Input.action_release(&"player_attack")
	await _wait_seconds(0.21)
	_enemy.position = Vector2(11, 0)
	await _wait_seconds(0.1)
	if _enemy.health != 100:
		_failures.append("Player dealt damage in recovery")
	await _cleanup()

	await _dummy(Vector2(11, 0))
	Input.action_press(&"player_attack")
	await _wait_seconds(0.18)
	Input.action_release(&"player_attack")
	await physics_frame
	Input.action_press(&"player_attack")
	await physics_frame
	Input.action_release(&"player_attack")
	await _wait_seconds(0.4)
	if _enemy.health != 100 - 2 * _player.player_data.attack_damage:
		_failures.append("Buffered follow-up failed against continuous overlap")
	await _cleanup()

	await _dummy(Vector2(11, 0))
	Input.action_press(&"player_attack")
	await _wait_seconds(0.46)
	Input.action_release(&"player_attack")
	await _wait_seconds(0.12)
	if _player.state_machine.is_in_state(&"charge_build"):
		_failures.append("Early release trapped player in charge build")
	await _wait_seconds(0.95)
	if _enemy.health != 100 - _player.player_data.attack_damage:
		_failures.append("Partial hold awarded a fully charged hit")
	await _cleanup()

func _check_pack() -> void:
	await _setup()
	var ally: BaseNpc = load("res://game/actors/enemies/scenes/goblin.tscn").instantiate()
	ally.npc_data = ally.npc_data.duplicate()
	ally.npc_data.target_group = &"no_targets"
	ally.npc_data.roam_radius = 0
	ally.position = Vector2(17, 0)
	_stage.add_child(ally)
	_enemy.set_facing_from_direction(Vector2.LEFT)
	_enemy.request_attack()
	await _wait_seconds(0.32)
	if ally.health != ally.max_health:
		_failures.append("Enemy injured its pack mate")
	await _cleanup()

func _check_aim_and_charge() -> void:
	# A real click must beat facing. Viewport coordinates include camera transforms.
	await _dummy(Vector2(-11, -9))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = _player.get_global_transform_with_canvas() * Vector2(-32, -26)
	click.pressed = true
	root.push_input(click, true)
	await physics_frame
	click.pressed = false
	root.push_input(click, true)
	await _wait_seconds(0.18)
	if _enemy.health != 100 - _player.player_data.attack_damage:
		_failures.append("Mouse aim did not land a diagonal strike behind the player")
	await _cleanup()

	await _dummy(Vector2(-10, 0))
	Input.action_press(&"player_attack")
	await _wait_seconds(0.85)
	if _enemy.health != 100 or not _player.state_machine.is_in_state(&"charge_loop"):
		_failures.append("Back hit or incorrect full charge timing")
	Input.action_press(&"player_left")
	Input.action_release(&"player_attack")
	await _wait_seconds(0.14)
	Input.action_release(&"player_left")
	var charged := roundi(_player.player_data.attack_damage * _player.player_data.charged_attack_damage_multiplier)
	if _enemy.health != 100 - charged:
		_failures.append("Charged release did not turn and hit exactly once")
	await _wait_seconds(0.4)
	if _player.hit_box.get_meta("damage") != _player.player_data.attack_damage:
		_failures.append("Charged damage leaked into subsequent swings")
	await _cleanup()

	await _dummy(Vector2(15, 0))
	_player.enter_dialog()
	Input.action_press(&"player_attack")
	await _wait_seconds(0.05)
	Input.action_release(&"player_attack")
	_player.exit_dialog()
	await _wait_seconds(0.25)
	if _enemy.health != 100:
		_failures.append("Dialog input leaked into an attack")
	await _cleanup()

func _check_enemy_commitment() -> void:
	await _setup()
	_enemy.position = Vector2(0, -11)
	_enemy.npc_data.attack_windup = 0.25
	await _wait_seconds(0.1)
	if _player.health != 100 or not _enemy.state_machine.is_in_state(&"attack"):
		_failures.append("Vertical attack did not telegraph before damage")
	_player.position = Vector2(13, -11)
	await _wait_seconds(0.35)
	if _player.health != 100:
		_failures.append("Monster redirected a committed swing after a sidestep")
	await _cleanup()

	await _setup()
	await _wait_seconds(0.08)
	var seen := _player.position
	RegionArt.barrier(_stage, Vector2(10, 0), Vector2(2, 45))
	_player.position = Vector2(-15, 4)
	await _wait_seconds(0.10)
	if _enemy.has_enemy_target() or _enemy.patrol_target.distance_to(seen) > 6.0:
		_failures.append("Hunter followed hidden player instead of last sighting")
	await _cleanup()

	await _setup()
	await _wait_seconds(0.06)
	_enemy.npc_data.leash_distance = 42.0
	_enemy.position = Vector2(90, 0)
	_player.position = Vector2(102, 0)
	await _wait_seconds(0.3)
	if _enemy.has_enemy_target() or _enemy.position.x >= 86:
		_failures.append("Hunter did not release a nearby target beyond its leash")
	await _cleanup()

func _check_species() -> void:
	for species: String in ["bat", "wolf", "warg", "skeleton", "zombie", "wild_orc", "base_orc", "goblin"]:
		await _dummy(Vector2(50, 0))
		var enemy: BaseNpc = load("res://game/actors/npcs/base_npc.tscn").instantiate()
		var path := "res://game/resources/actors/enemies/%s_npc_data.tres" % species
		enemy.npc_data = load(path).duplicate()
		enemy.npc_data.roam_radius = 0.0
		enemy.npc_data.target_group = &"no_targets"
		enemy.position = Vector2(11, 0)
		_stage.add_child(enemy)
		enemy.set_facing_from_direction(Vector2.LEFT)
		enemy.request_attack()
		await _wait_seconds(enemy.npc_data.attack_windup * 0.4)
		if _player.health != 100:
			_failures.append("%s dealt damage during windup" % species)
		await _wait_seconds(enemy.strike_duration())
		if _player.health != 100 - enemy.npc_data.attack_damage:
			_failures.append("%s missed its close-range strike" % species)
		if not enemy.hit_box_shape.disabled:
			_failures.append("%s retained a live weapon after recovery" % species)
		if enemy.npc_data.breakaway_speed > 0.0 and absf(enemy.position.y) < 2:
			_failures.append("%s failed to peel off after a pass" % species)
		await _cleanup()

func _run() -> void:
	var cognition: Node = root.get_node("NpcCognition")
	cognition.save_game.path = OS.get_temp_dir().path_join("arcadia-combat-contact-%d.json" % OS.get_process_id())
	cognition.save_game.from_data(NpcWorldSave.new().to_data())
	await _check_player_swings()
	await _check_pack()
	await _check_aim_and_charge()
	await _check_enemy_commitment()
	await _check_species()
	await _setup()
	for frame: int in range(Engine.physics_ticks_per_second * 5):
		await physics_frame
	if _player.health == 100:
		_failures.append("Enemy swings never damaged a stationary player")
	print("Stationary combat: player health=", _player.health, " separation=", _enemy.position - _player.position,
		" swings=", _swings, " facing=", _enemy.facing, " hitbox=", _enemy.hit_box_shape.position)
	await _cleanup()
	await _setup()
	var swing_cycle: int = roundi(Engine.physics_ticks_per_second * 0.6)
	var swing_release: int = roundi(Engine.physics_ticks_per_second * 0.1)
	for frame: int in range(Engine.physics_ticks_per_second * 5):
		Input.action_press(&"player_right")
		if frame % swing_cycle == 0:
			Input.action_press(&"player_attack")
		elif frame % swing_cycle == swing_release:
			Input.action_release(&"player_attack")
		await physics_frame
	if _enemy.health > 98:
		_failures.append("Enemy continually backed away from the player's advancing swings")
	print("Advancing combat: enemy health=", _enemy.health, " player health=", _player.health,
		" separation=", _enemy.position - _player.position)
	await _cleanup()
	await _setup()
	_enemy.position = Vector2(-24, 0)
	Input.action_press(&"player_right")
	Input.action_press(&"player_run")
	for frame: int in range(Engine.physics_ticks_per_second * 8):
		await physics_frame
	if _player.health == 100:
		_failures.append("Faster pursuing enemy tracked the player without ever landing a hit")
	print("Running combat: player health=", _player.health, " separation=", _enemy.position - _player.position)
	await _cleanup()
	await _setup()
	_enemy.npc_data.ai_enabled = false
	_enemy.position = Vector2(12, 0)
	_enemy.state_machine.transition_to(&"idle")
	_enemy.set_facing_from_direction(Vector2.LEFT)
	RegionArt.barrier(_stage, Vector2(6, 0), Vector2(1, 32))
	await physics_frame
	_player.state_machine.transition_to(&"attack")
	_enemy.state_machine.transition_to(&"attack")
	for frame: int in range(Engine.physics_ticks_per_second):
		await physics_frame
	if _player.health < 100 or _enemy.health < 100:
		_failures.append("An actual swing dealt damage through a wall")
	await _cleanup()
	print("Combat contact failures: ", _failures)
	DirAccess.remove_absolute(cognition.save_game.path)
	quit(0 if _failures.is_empty() else 1)
