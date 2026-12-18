extends "res://game/actors/player/states/player_state.gd"

func enter(_previous_state: Node, _data: Dictionary = {}) -> void:
	get_player().play_animation(&"charge_loop", true, 1.0)

func physics_update(_delta: float) -> void:
	var player := get_player()
	if player.is_input_blocked():
		transition_to_default_state()
	elif not player.is_attack_held():
		player.read_move_input()
		transition_to(&"charge_attack")
	else:
		player.advance_charge(1.0)

func exit() -> void:
	get_player().show_melee_phase(&"")
