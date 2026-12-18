class_name BasePlayer
extends BaseActor

const PlayerDataResource = preload("res://game/resources/actors/player_data.gd")
const InventoryDataResource = preload("res://game/items/inventory/inventory_data.gd")
const InventoryStackDataResource = preload("res://game/items/inventory/inventory_stack_data.gd")
const DroppedItemScene: PackedScene = preload("res://game/items/drops/dropped_item.tscn")

## Shared player state, input, and helper methods for a reusable node-based state machine.

const SHARDS_PER_HEART := 4
const MOVE_LEFT_ACTION: StringName = &"player_left"
const MOVE_RIGHT_ACTION: StringName = &"player_right"
const MOVE_UP_ACTION: StringName = &"player_up"
const MOVE_DOWN_ACTION: StringName = &"player_down"
const ATTACK_ACTION: StringName = &"player_attack"
const JUMP_ACTION: StringName = &"player_jump"
const RUN_ACTION: StringName = &"player_run"

## Data resource containing player movement, combat, facing, and animation tuning.
@export var player_data: PlayerDataResource
## Mutable inventory resource used for item pickups and inventory UI.
@export var inventory_data: InventoryDataResource
## Distance in front of the player where inventory drops are placed.
@export_range(8.0, 48.0, 1.0) var inventory_drop_distance: float = 16.0
## Seconds before player-dropped items can be picked up again.
@export_range(0.0, 5.0, 0.05) var inventory_drop_pickup_delay: float = 1.0

var _move_input: Vector2 = Vector2.ZERO
var move_input: Vector2:
	get:
		return _move_input
var _last_heading := Vector2.RIGHT
var _buffered_aim := Vector2.ZERO
var _swing_aim := Vector2.RIGHT
var _mouse_swing := false
var _attack_buffer_remaining: float = 0.0
var _invulnerable_remaining: float = 0.0
var _seconds_since_damage: float = INF
var _regen_progress: float = 0.0
var _hurt_knockback_velocity: Vector2 = Vector2.ZERO
var _dialog_locked: bool = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_action_pressed(ATTACK_ACTION) \
			and not is_input_blocked() and health > 0:
		var offset: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		_buffered_aim = offset.normalized() if offset.length_squared() > 9 else Vector2.ZERO
		_attack_buffer_remaining = maxf(player_data.attack_buffer_time, get_physics_process_delta_time())
		get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"player_surrender") and not _dialog_locked and health > 0:
		surrender()
		get_viewport().set_input_as_handled()

func surrender() -> void:
	set_hitbox_enabled(false)
	clear_attack_buffer()
	if state_machine.get_current_state_name() in [&"attack", &"charge_attack", &"charge_build",
			&"charge_loop", &"run", &"walk"]:
		state_machine.transition_to(&"idle", {}, true)
	var event := WorldEvent.new()
	event.kind = &"actor_surrendered"
	event.subject = self
	get_node("/root/WorldEvents").publish(event)

func set_hitbox_enabled(enabled: bool) -> void:
	super.set_hitbox_enabled(enabled)
	if enabled and is_inside_tree():
		var event := WorldEvent.new()
		event.kind = &"actor_brandished_weapon"
		event.subject = self
		get_node("/root/WorldEvents").publish(event)

@onready var pickup_area: Area2D = $PickupArea

func get_perceived_name() -> String:
	return player_data.display_name if player_data != null else "Den"

func get_social_identity() -> Dictionary:
	return player_data.social_identity() if player_data != null else {"id": "player", "name": "Den", "sex": "Male"}

# -- Lifecycle ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_poll_attack_input()
	super._physics_process(delta)
	_attack_buffer_remaining = maxf(_attack_buffer_remaining - delta, 0.0)
	_advance_recovery(delta)
	_collect_overlapping_drops()

func _ready() -> void:
	assert(player_data != null, "BasePlayer requires a PlayerData resource.")
	assert(player_data.sprite_frames != null, "BasePlayer requires a SpriteFrames resource.")
	assert(inventory_data != null, "BasePlayer requires an InventoryData resource.")

	add_to_group("players")
	setup_actor(
		player_data.max_health,
		player_data.starting_facing,
		player_data.sprite_frames,
		player_data.combat_layers,
		player_data.attack_damage
	)
	_last_heading = Vector2.LEFT if facing == Facing.LEFT else Vector2.RIGHT
	_swing_aim = _last_heading
	_connect_pickup_area()
	_connect_dialog_manager()
	state_machine.initialize(self)

## Recompute from the saved total so loading a world never stacks the bonus twice.
func apply_heart_shards(count: int) -> void:
	max_health = player_data.max_health + floori(float(count) / SHARDS_PER_HEART)
	set_health(max_health)

func get_inventory_data() -> InventoryDataResource:
	return inventory_data

func set_inventory_data(next_inventory_data: InventoryDataResource) -> void:
	assert(next_inventory_data != null, "BasePlayer requires an InventoryData resource.")
	inventory_data = next_inventory_data

func drop_inventory_slot(slot_index: int) -> bool:
	return drop_inventory_stack(slot_index)

func drop_inventory_stack(slot_index: int, amount: int = -1) -> bool:
	var stack := inventory_data.drop_from_slot(slot_index, amount)
	if stack.is_empty():
		return false

	if not _spawn_inventory_drop(stack):
		inventory_data.add_item(stack.item, stack.count)
		return false

	return true

func _spawn_inventory_drop(stack: InventoryStackDataResource) -> bool:
	var drop_scene := DroppedItemScene
	if stack.item != null and stack.item.world_drop_scene != null:
		drop_scene = stack.item.world_drop_scene

	var drop := drop_scene.instantiate() as DroppedItem
	if drop == null:
		return false

	drop.configure(stack.item, stack.count, inventory_drop_pickup_delay)
	var parent := get_parent()
	if parent != null:
		parent.add_child(drop)
	else:
		get_tree().current_scene.add_child(drop)

	var drop_direction := Vector2.RIGHT if facing == Facing.RIGHT else Vector2.LEFT
	drop.global_position = global_position + drop_direction * inventory_drop_distance
	drop.reset_physics_interpolation()
	return true

# -- Combat -------------------------------------------------------------------

func take_damage(amount: int = 1, source: Area2D = null) -> void:
	if health <= 0 or state_machine.is_in_state(&"dead"):
		return

	set_health(health - maxi(amount, 0))
	clear_attack_buffer()
	set_hitbox_enabled(false)
	if amount > 0:
		report_damage_event(source)
		flash_hit()
		_seconds_since_damage = 0.0
		_regen_progress = 0.0
		_invulnerable_remaining = player_data.hurt_invulnerability_time
		_hurt_knockback_velocity = _get_hit_reaction_direction(source) \
			* player_data.hurt_knockback_speed
	if health <= 0:
		die()
		return

	state_machine.transition_to(&"hurt", {}, true)

func die() -> void:
	if state_machine.is_in_state(&"dead"):
		return

	clear_attack_buffer()
	set_hitbox_enabled(false)
	hurt_box.set_deferred("monitoring", false)
	hurt_box.set_deferred("monitorable", false)
	_emit_health_changed()
	state_machine.transition_to(&"dead", {}, true)
	velocity = Vector2.ZERO
	died.emit()

func set_attack_damage_override(multiplier: float = 1.0) -> void:
	_set_attack_damage(maxi(int(round(float(player_data.attack_damage) * multiplier)), 1))

func reset_attack_damage_override() -> void:
	hit_box.set_meta(&"charged", false)
	_set_attack_damage(maxi(player_data.attack_damage, 1))

func clear_attack_buffer() -> void:
	_buffered_aim = Vector2.ZERO
	_attack_buffer_remaining = 0.0

## Spends a remembered attack press and returns the state to enter, or &"" if none.
func consume_attack_transition() -> StringName:
	if is_input_blocked():
		clear_attack_buffer()
		return &""
	if _attack_buffer_remaining <= 0.0:
		return &""
	_mouse_swing = not _buffered_aim.is_zero_approx()
	_swing_aim = _buffered_aim if _mouse_swing else _last_heading
	clear_attack_buffer()
	return &"attack"

## Snapshot the aim at commitment. Steering during the cut cannot sweep through
## the player's back or rotate a live collider.
func begin_swing(charged: bool) -> float:
	if charged:
		set_charged_attack_damage()
		_update_charge_aim()
	else:
		reset_attack_damage_override()
	var reach := player_data.charged_reach if charged else player_data.attack_reach
	var width := player_data.charged_width if charged else player_data.attack_width
	aim_melee(_swing_aim, reach, width, charged)
	var duration := player_data.charged_duration if charged else player_data.swing_duration
	play_timed_animation(&"charge_attack" if charged else &"attack", duration)
	return duration

func advance_swing(fraction: float, charged: bool) -> void:
	read_move_input()
	const START := 0.10
	var end := 0.52 if charged else 0.47
	var active := fraction >= START and fraction < end
	if active != _attack_hitbox_enabled:
		set_hitbox_enabled(active)
	if active:
		show_melee_phase(&"swing", inverse_lerp(START, end, fraction))
	else:
		show_melee_phase(&"")
	var speed := player_data.move_speed * lerpf(0.42, 0.94, smoothstep(end, 1.0, fraction))
	var step := 0.0
	if active:
		step = player_data.strike_step_speed * (1.3 if charged else 1.0)
	apply_velocity(_move_input * speed + melee_direction * step)

func begin_charge() -> float:
	play_timed_animation(&"charge_build", player_data.charge_time)
	return player_data.charge_time

func advance_charge(fraction: float) -> void:
	read_move_input()
	_update_charge_aim()
	play_animation(&"charge_loop" if state_machine.is_in_state(&"charge_loop") else &"charge_build",
		false, animated_sprite.speed_scale)
	show_melee_phase(&"charge", fraction)
	apply_action_velocity(false)

func _update_charge_aim() -> void:
	if _mouse_swing:
		var aim := get_local_mouse_position()
		if aim.length_squared() > 9.0:
			_swing_aim = aim.normalized()
	elif has_move_input():
		_swing_aim = _move_input.normalized()
	if absf(_swing_aim.x) > 0.01:
		facing = Facing.LEFT if _swing_aim.x < 0 else Facing.RIGHT
	set_vertical_facing(_swing_aim)

func hurt_stun_time() -> float:
	return player_data.hurt_stun_time

func apply_hurt_reaction(delta: float) -> void:
	apply_velocity(_hurt_knockback_velocity)
	_hurt_knockback_velocity = _hurt_knockback_velocity.move_toward(
		Vector2.ZERO, player_data.hurt_knockback_friction * delta)

func is_invulnerable() -> bool:
	return _invulnerable_remaining > 0.0

func is_attack_held() -> bool:
	if is_input_blocked():
		return false
	return Input.is_action_pressed(ATTACK_ACTION)

func is_jump_just_pressed() -> bool:
	if is_input_blocked():
		return false
	return Input.is_action_just_pressed(JUMP_ACTION)

func is_run_pressed() -> bool:
	if is_input_blocked():
		return false
	return Input.is_action_pressed(RUN_ACTION)

func is_input_blocked() -> bool:
	return _dialog_locked or get_tree().get_first_node_in_group(&"blocking_player_input") != null

func set_charged_attack_damage() -> void:
	hit_box.set_meta(&"charged", true)
	set_attack_damage_override(player_data.charged_attack_damage_multiplier)

func current_walk_speed() -> float:
	return player_data.move_speed

func current_run_speed() -> float:
	return player_data.move_speed * player_data.run_speed_multiplier

func current_move_speed() -> float:
	return current_run_speed() if is_run_pressed() else current_walk_speed()

func current_walk_animation_speed() -> float:
	return player_data.run_animation_multiplier if is_run_pressed() else 1.0

# -- Movement -----------------------------------------------------------------

func read_move_input() -> void:
	if is_input_blocked():
		_move_input = Vector2.ZERO
		return

	_move_input = Input.get_vector(
		MOVE_LEFT_ACTION,
		MOVE_RIGHT_ACTION,
		MOVE_UP_ACTION,
		MOVE_DOWN_ACTION
	)
	if has_move_input():
		_last_heading = _move_input.normalized()

func has_move_input() -> bool:
	return _move_input != Vector2.ZERO

func set_facing_from_move_input() -> void:
	if _move_input.x < 0.0:
		facing = Facing.LEFT
		_update_hit_box_facing()
	elif _move_input.x > 0.0:
		facing = Facing.RIGHT
		_update_hit_box_facing()
	set_vertical_facing(_move_input)

func apply_action_velocity(stop_movement: bool) -> void:
	if stop_movement:
		apply_velocity(Vector2.ZERO)
		return
	apply_velocity(_move_input * player_data.move_speed * player_data.action_speed_multiplier)

# -- Dialog -------------------------------------------------------------------

func enter_dialog() -> void:
	if state_machine.is_in_state(&"dead"):
		return

	_dialog_locked = true
	clear_attack_buffer()
	set_hitbox_enabled(false)
	state_machine.transition_to(&"interaction", {}, true)

func exit_dialog() -> void:
	if not _dialog_locked:
		return

	_dialog_locked = false
	if state_machine.is_in_state(&"dead"):
		return

	state_machine.transition_to(&"idle", {}, true)

# -- Private helpers ----------------------------------------------------------

## Remember every press, even mid-swing or mid-stagger, so the next swing starts on time.
func _poll_attack_input() -> void:
	if health <= 0 or is_input_blocked():
		clear_attack_buffer()
	elif Input.is_action_just_pressed(ATTACK_ACTION) \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_attack_buffer_remaining = maxf(player_data.attack_buffer_time, get_physics_process_delta_time())

func _advance_recovery(delta: float) -> void:
	_invulnerable_remaining = maxf(_invulnerable_remaining - delta, 0.0)
	_seconds_since_damage += delta
	var interval: float = player_data.health_regen_interval
	if interval <= 0.0 or health <= 0 or health >= max_health \
		or _seconds_since_damage < player_data.health_regen_delay:
		return
	_regen_progress += delta
	if _regen_progress >= interval:
		_regen_progress -= interval
		set_health(health + 1)

func _sprite_alpha() -> float:
	if _invulnerable_remaining <= 0.0 or health <= 0:
		return 1.0
	return 0.45 if int(_invulnerable_remaining * 14.0) % 2 == 0 else 1.0

func _connect_dialog_manager() -> void:
	var dialog_manager := get_node_or_null("/root/DialogManager")
	if dialog_manager == null:
		return

	if not dialog_manager.is_connected("dialog_started", _on_dialog_started):
		dialog_manager.connect("dialog_started", _on_dialog_started)
	if not dialog_manager.is_connected("dialog_finished", _on_dialog_finished):
		dialog_manager.connect("dialog_finished", _on_dialog_finished)

func _connect_pickup_area() -> void:
	if not pickup_area.area_entered.is_connected(_on_pickup_area_entered):
		pickup_area.area_entered.connect(_on_pickup_area_entered)

func _collect_overlapping_drops() -> void:
	for area: Area2D in pickup_area.get_overlapping_areas():
		_try_collect_drop(area)

func _try_collect_drop(area: Area2D) -> void:
	if area == null or not area.has_method("collect_into"):
		return

	area.call("collect_into", inventory_data)

func _receive_hit(area: Area2D, damage: int) -> void:
	take_damage(damage, area)

# -- Signal callbacks ---------------------------------------------------------

func _on_dialog_started(_source: Node, _text: String) -> void:
	enter_dialog()

func _on_dialog_finished(_source: Node) -> void:
	exit_dialog()

func _on_pickup_area_entered(area: Area2D) -> void:
	_try_collect_drop(area)
