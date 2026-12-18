extends "res://game/actors/player/states/player_state.gd"

var _elapsed := 0.0
var _duration := 0.0
var _charged := false

func enter(_previous_state: Node, _data: Dictionary = {}) -> void:
	_elapsed = 0.0
	_charged = get_state_name() == &"charge_attack"
	_duration = get_player().begin_swing(_charged)
	get_player().advance_swing(0.0, _charged)

func exit() -> void:
	_exit_attack_cleanup()

func physics_update(delta: float) -> void:
	var player := get_player()
	if player.is_input_blocked():
		transition_to_default_state()
		return
	_elapsed += delta
	if _elapsed + 0.00001 < _duration:
		player.advance_swing(_elapsed / _duration, _charged)
		return
	player.read_move_input()
	if not player.consume_attack_transition().is_empty():
		machine.transition_to(&"attack", {}, true)
	elif not _charged and player.is_attack_held():
		transition_to(&"charge_build")
	else:
		transition_to_default_state()

# Physics owns the hit window and recovery independently of render frame rate.
func animation_finished() -> void:
	pass
