extends "res://game/actors/npcs/states/npc_state.gd"

var _elapsed := 0.0

func enter(_previous_state: Node, _data: Dictionary = {}) -> void:
	_elapsed = 0.0
	get_npc().begin_strike()

func exit() -> void:
	get_npc().finish_melee()

func physics_update(delta: float) -> void:
	var npc := get_npc()
	_elapsed += delta
	if _elapsed >= npc.strike_duration():
		transition_to_default_state()
	else:
		npc.advance_strike(_elapsed, delta)

func animation_finished() -> void:
	# The physics clock owns recovery, even when a short clip ends early.
	pass
