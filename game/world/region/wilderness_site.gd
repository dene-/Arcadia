@tool
extends RefCounted

## Stable quest destination. All coordinates are terrain cells, including anchors.
## A roster is keyed by local slot so unrelated encounters can change independently.
var id: StringName
var title: String
var theme: StringName
var center: Vector2i
var anchors: Dictionary[StringName, Vector2i]
var roster: Dictionary[StringName, StringName] = {}

func _init(key: StringName, label: String, style: StringName, cell: Vector2i) -> void:
	id = key
	title = label
	theme = style
	center = cell
	anchors = {&"visit": cell, &"search": cell + Vector2i(0, -3),
		&"escort": cell + Vector2i(0, 3)}

## Translate a quest target to an outdoor actor position.
func position_for(role: StringName) -> Vector2:
	return Vector2(anchors[role] * 8)
