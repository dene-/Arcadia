extends "res://game/actors/player/states/player_state.gd"

var _elapsed := 0.0
var _duration := 0.0

func enter(_previous_state: Node, _data: Dictionary = {}) -> void:
	_elapsed = 0.0
	_duration = get_player().begin_charge()

func physics_update(delta: float) -> void:
	var player := get_player()
	if not player.is_attack_held():
		transition_to_default_state()
		return
	_elapsed += delta
	if _elapsed >= _duration:
		transition_to(&"charge_loop")
	else:
		player.advance_charge(_elapsed / _duration)

func exit() -> void:
	get_player().show_melee_phase(&"")

func animation_finished() -> void:
	pass
