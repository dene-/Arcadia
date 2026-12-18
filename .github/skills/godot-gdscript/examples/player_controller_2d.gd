class_name PlayerController2D
extends CharacterBody2D

## Standalone input example. Arcadia's player routes movement through BasePlayer and its states.
@export var speed: float = 40.0

func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector(&"player_left", &"player_right", &"player_up", &"player_down")
	velocity = direction * speed
	move_and_slide()
