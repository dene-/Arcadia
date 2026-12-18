@tool
extends AnimatedSprite2D

## Used only when Resident ID is empty. Make unique before tuning a single visitor.
@export var visitor_data: NpcData:
	set(value):
		visitor_data = value
		if is_node_ready():
			_refresh()

## Leave empty for a new visitor. Each named resident can occur once per region.
@export var resident_id: String:
	set(value):
		resident_id = value
		if is_node_ready():
			_refresh()
@export_enum("resident", "goblin", "base_orc", "wild_orc", "bat", "wolf", "warg", "skeleton", "zombie")
var species := "resident":
	set(value):
		species = value
		if is_node_ready():
			_refresh()
## Optional quest assignment for a guard. Ordinary enemies need neither field.
@export var site_id: StringName
@export var slot: StringName

static var _preview_population: TownPopulation

func _validate_property(property: Dictionary) -> void:
	if property.name == "resident_id":
		var ids := PackedStringArray([""])
		for id: String in TownPopulation.FOUNDERS.values():
			ids.append(id)
		for person: Array in TownPopulation.MEMBERS:
			ids.append(person[0])
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(ids)
	elif property.name in ["sprite_frames", "animation", "frame", "frame_progress"]:
		property.usage = PROPERTY_USAGE_NONE

func _get_configuration_warnings() -> PackedStringArray:
	if species != "resident":
		return []
	if resident_id.is_empty():
		if visitor_data == null or visitor_data.sprite_frames == null:
			return ["Assign visitor data with sprite frames or choose a resident ID."]
	elif get_parent() != null:
		for sibling: Node in get_parent().get_children():
			if sibling != self and sibling.get_script() == get_script() \
					and sibling.resident_id == resident_id:
				return ["Duplicate resident ID. Clear it for a visitor or choose a different ID."]
	return []

func _ready() -> void:
	if Engine.is_editor_hint():
		_refresh()

func _refresh() -> void:
	if _preview_population == null:
		_preview_population = TownPopulation.new()
		_preview_population.ensure_population(274415)
	show_actor(_preview_population)
	update_configuration_warnings()

func show_actor(population: TownPopulation) -> void:
	var data := actor_data(population)
	if data == null or data.sprite_frames == null:
		sprite_frames = null
		return
	sprite_frames = data.sprite_frames
	if sprite_frames is ActorSpriteFrames:
		sprite_frames.ensure_built()
	if sprite_frames.has_animation(&"idle"):
		animation = &"idle"

func actor_data(population: TownPopulation) -> NpcData:
	if species != "resident":
		var source: NpcData = load("res://game/resources/actors/enemies/%s_npc_data.tres" % species)
		var enemy := source.duplicate() as NpcData
		enemy.roam_radius = 16.0
		return enemy
	if resident_id.is_empty() and visitor_data != null:
		return visitor_data.duplicate() as NpcData
	if not population.people.has(resident_id):
		return null
	var person: Dictionary = population.people[resident_id]
	var data: NpcData
	if TownPopulation.FOUNDERS.values().has(resident_id):
		var path := "res://game/resources/actors/humans/%s_npc_data.tres" % person.job
		data = load(path).duplicate()
		data.sprite_frames = TownResidentArt.with_work(data.sprite_frames, person.job)
	else:
		data = NpcData.new()
		data.able_to_chat = true
		data.combat_layers = preload("res://game/resources/combat/combat_layers_default.tres")
		data.sprite_frames = TownResidentArt.frames_for(person)
		data.max_health = 10 if person.job == "guard" else 3
		if person.job == "guard":
			data.attack_damage = 2
	data.profile = population.profile_for(resident_id)
	data.roam_radius = 12.0
	return data
