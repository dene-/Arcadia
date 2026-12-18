@tool
extends Node2D

## Add actors and scenery to the saved terrain once on scene load.
## Editor preview never reads or writes the player's save.
const PROFILE = preload("res://game/world/life/npc_procedural_profile.gd")

@export_range(0.0, 24.0, 0.25) var preview_hour: float = 12.0:
	set(value):
		preview_hour = value
		if Engine.is_editor_hint() and is_instance_valid(atmosphere):
			atmosphere.set_minute(value * 60.0)
var layout := RegionLayout.new()
var atmosphere: RegionAtmosphere
## The runtime World opts into live actors before Region enters the tree.
var live := false

func _ready() -> void:
	layout.bind(self)
	if not live:
		populate()

## Gameplay waits for World to load the save before placing residents.
func populate() -> void:
	if atmosphere != null:
		return
	var art := RegionArt.new()
	if not art.available():
		var warning := Label.new()
		warning.text = "World art missing. Run tools/art/import_world_packs.gd\nwith your owned Minifantasy ZIPs, then reopen Godot."
		warning.add_theme_font_size_override("font_size", 8)
		warning.position = Vector2(-110, -30)
		add_child(warning)
		push_error(warning.text)
		return
	atmosphere = RegionAtmosphere.new()
	if live:
		for layer: TileMapLayer in [$Ground, $Paths, $GroundDetails]:
			layer.material = atmosphere.ground
		$Cobbles.material = art.detail
		_prepare_crossings()
	_build_boundary(self)
	atmosphere.set_layout(layout)
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	art.atmosphere = atmosphere
	if not Engine.is_editor_hint():
		$Crops.material = atmosphere.crops
		$Fences.material = atmosphere.exposed
		$Plants.material = atmosphere.crops
		$Overgrowth.material = atmosphere.crops
		$Debris.material = art.detail
		$Woodland.material = atmosphere.woodland
		$Props.material = art.detail
		$OutdoorProps.material = atmosphere.exposed
		$Outbuildings.material = atmosphere.buildings
		$PottedPlants.material = atmosphere.plants
		atmosphere.paint_shadows($Woodland, $Fences, layout.prop_layers)
		for item: RegionLayout.ObjectScene in layout.objects:
			item.apply_effects(art)
		for mill: AnimatedSprite2D in layout.mills:
			atmosphere.windmill(mill)
		_place_actors()
	atmosphere.set_minute(720.0 if live else preview_hour * 60.0)

## Water stays painted. Move the collision-free deck with its bridge instance.
func _prepare_crossings() -> void:
	var river: TileMapLayer = $River
	for cell: Vector2i in river.get_used_cells():
		var coords := river.get_cell_atlas_coords(cell)
		var data := river.get_cell_tile_data(cell)
		if data == null:
			continue
		var alternative := river.get_cell_alternative_tile(cell)
		if layout.is_bridge(cell) and data.get_collision_polygons_count(0) > 0:
			river.set_cell(cell, 0, coords, 1)
		elif alternative == 1 and not layout.is_bridge(cell):
			river.set_cell(cell, 0, coords, 0)

func _place_actors() -> void:
	var population := TownPopulation.new()
	if not live:
		population.ensure_population(274415)
		for marker: RegionLayout.ActorPlacement in layout.actors:
			marker.show_actor(population)
		return
	var save: NpcWorldSave = get_node("/root/NpcCognition").save_game
	population = save.population
	population.ensure_population(save.region_seed)
	var cemetery := TownCemetery.new()
	cemetery.name = "Cemetery"
	cemetery.residents.assign(population.people.keys())
	add_child(cemetery)
	var scene: PackedScene = load("res://game/actors/npcs/base_npc.tscn")
	var seen: Dictionary[String, bool] = {}
	for marker: RegionLayout.ActorPlacement in layout.actors:
		marker.hide()
		var id := marker.resident_id
		var visitor := marker.species == "resident" and id.is_empty()
		var resident := marker.species == "resident" and not visitor
		if visitor and (marker.visitor_data == null or marker.visitor_data.sprite_frames == null):
			push_warning("Visitor needs NpcData with sprite frames at %s" % marker.get_path())
			continue
		if resident:
			if seen.has(id) or not population.people.has(id):
				push_warning("Missing or repeated resident ID at %s" % marker.get_path())
				continue
			seen[id] = true
			if save.is_dead(StringName(id)):
				continue
		var npc: BaseNpc = scene.instantiate()
		npc.position = to_local(marker.global_position)
		npc.npc_data = marker.actor_data(population)
		if resident:
			var person: Dictionary = population.people[id]
			var temperament := save.life.personality_for(id, save.get_npc_seed())
			NpcTemperament.apply(npc.npc_data.profile, temperament)
			if not TownPopulation.FOUNDERS.values().has(id):
				PROFILE.apply(npc.npc_data.profile, person, temperament)
			npc.name = id.to_pascal_case()
			npc.add_to_group(&"town_residents")
			if person.job == "guard":
				npc.add_to_group(&"town_guards")
		elif visitor:
			npc.name = marker.name
		else:
			npc.name = marker.name
			npc.set_meta(&"site_id", marker.site_id)
			npc.set_meta(&"slot", marker.slot)
			npc.set_meta(&"species", StringName(marker.species))
		add_child(npc, true)

func _build_boundary(parent: Node2D) -> void:
	var bounds := Rect2(RegionLayout.BOUNDS.position * 8, RegionLayout.BOUNDS.size * 8)
	RegionArt.barrier(parent, Vector2(bounds.position.x - 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(bounds.end.x + 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(0, bounds.position.y - 4), Vector2(bounds.size.x, 8))
	RegionArt.barrier(parent, Vector2(0, bounds.end.y + 4), Vector2(bounds.size.x, 8))
