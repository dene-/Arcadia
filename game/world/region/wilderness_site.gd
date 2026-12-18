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

## Place the signature prop first, followed by its surrounding details.
const DRESSING: Dictionary[StringName, Array] = {
	&"watch": ["weapon_bin", "spear_rack", "weapon_crate", "sign_watch", "crate", "spear_rack"],
	&"forge": ["furnace", "quench", "anvil", "weapon_bin", "weapon_crate", "bucket"],
	&"logging": ["sawhorse", "log_b", "stump", "log", "crate", "stump"],
	&"barrow": ["grave_tall", "grave_wide", "grave_small", "stone_slim", "grave_small", "grave_tall"],
	&"shrine": ["standing_stone", "standing_stone_c", "menhir", "standing_stone_b", "pot_red", "pot_white"],
	&"ruins": ["pillar", "pillar", "standing_stone_c", "menhir", "stone_slim", "grave_wide"],
	&"den": ["boulder", "snag", "log_b", "boulder_mossy", "stump", "boulder"],
	&"farm": ["haystack", "scarecrow", "hay_fork", "trough", "bale", "bucket"],
	&"spring": ["well", "pot_green", "bucket", "signpost", "pot_white", "pot_red"],
	&"marsh": ["willow", "snag_b", "boulder_mossy", "log", "snag", "pot_green"],
}
# Workshop equipment hugs one edge. Monuments follow a broken crescent.
# Animal dens and marshes spill into the trees.
const YARD: Array[Vector2i] = [Vector2i(-5, -4), Vector2i(-2, -5),
	Vector2i(-6, -1), Vector2i(4, -3), Vector2i(6, -3), Vector2i(-5, 3)]
const ARC: Array[Vector2i] = [Vector2i(-5, -2), Vector2i(5, -3),
	Vector2i(2, -5), Vector2i(-2, -5), Vector2i(-6, 1), Vector2i(6, 2)]
const THICKET: Array[Vector2i] = [Vector2i(-5, -1), Vector2i(-4, -3),
	Vector2i(5, 4), Vector2i(-6, 2), Vector2i(2, 6), Vector2i(6, -1)]
const SPARE: Array[Vector2i] = [Vector2i(-7, 5), Vector2i(6, -6), Vector2i(-3, 6),
	Vector2i(4, 6), Vector2i(-6, -7), Vector2i(7, 0), Vector2i(-7, -2)]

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

func dress(layout: RegionLayout) -> void:
	var objects: Array = DRESSING[theme]
	var slots := YARD
	var plants: Array = ["fern", "weeds", "pebbles"]
	match theme:
		&"barrow", &"shrine", &"spring":
			slots = ARC
			plants = ["flowers", "flower_white", "flower_purple"]
		&"ruins":
			slots = ARC
		&"marsh":
			slots = THICKET
			plants = ["rush", "cattail_b", "mushroom"]
		&"den", &"logging":
			slots = THICKET
			plants = ["bush", "mushroom", "fern_b"]
	var index := 0
	var mirror := -1 if hash(id) % 2 == 0 else 1
	var occupied: Array[Vector2i] = []
	for local: Vector2i in slots + SPARE:
		var offset := Vector2i(local.x * mirror, local.y)
		if index == objects.size():
			break
		var spot := center + offset
		if layout.on_through_path(spot):
			continue
		if occupied.any(func(other: Vector2i) -> bool: return spot.distance_squared_to(other) < 4):
			continue
		occupied.append(spot)
		layout.props.append({"cell": spot, "name": objects[index], "mirrored": offset.x > 0})
		for step: int in [1, 2]:
			var edge := spot + Vector2i(signi(offset.x) * step, step % 2)
			layout.cover.append({"cell": edge, "name": plants[(index + step) % 3],
				"mirrored": step == 1})
		index += 1
