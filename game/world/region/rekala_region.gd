@tool
extends Node2D

## Fixed Rekala town with a deterministic surrounding region.
## Editor preview never reads or writes the player's save.
const WET_DETAILS: Array[Rect2i] = [Rect2i(8, 176, 16, 16), Rect2i(32, 176, 16, 16),
	Rect2i(56, 176, 16, 16), Rect2i(80, 176, 16, 16), Rect2i(112, 176, 16, 16)]
const DRY_DETAILS: Array[Rect2i] = [Rect2i(72, 32, 16, 32), Rect2i(88, 32, 16, 32),
	Rect2i(104, 32, 16, 32), Rect2i(120, 32, 16, 32), Rect2i(72, 64, 24, 16)]
@export_range(0.0, 24.0, 0.25) var preview_hour: float = 12.0:
	set(value):
		preview_hour = value
		if Engine.is_editor_hint() and is_instance_valid(generated):
			var sky := generated.get_node_or_null("Atmosphere") as RegionAtmosphere
			if sky != null:
				sky.set_minute(value * 60.0)
@export var preview_seed: int = 274415
@export var preview_in_editor: bool = true
@export var town_life_enabled: bool = true
@export_tool_button("Rebuild region preview") var rebuild_preview: Callable = rebuild
## Headless simulations advance independently of the real-time audio mixer.
var audio_enabled: bool = DisplayServer.get_name() != "headless"
var layout := RegionLayout.new()
var generated: Node2D

func _ready() -> void:
	if not Engine.is_editor_hint() or preview_in_editor:
		rebuild()

func rebuild() -> void:
	if is_instance_valid(generated):
		remove_child(generated)
		generated.queue_free()
	generated = Node2D.new()
	generated.name = "Region"
	generated.y_sort_enabled = true
	add_child(generated)
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var art := RegionArt.new()
	if not art.available():
		var warning := Label.new()
		warning.text = "World art missing. Run tools/art/import_world_packs.gd\nwith your owned Minifantasy ZIPs, then reopen Godot."
		warning.add_theme_font_size_override("font_size", 8)
		warning.position = Vector2(-110, -30)
		generated.add_child(warning)
		push_error(warning.text)
		return
	var world_seed: int = preview_seed
	if not Engine.is_editor_hint():
		var cognition: Node = get_node("/root/NpcCognition")
		if cognition.save_game.region_seed == 0:
			cognition.save_game.region_seed = randi_range(1, 2147483646)
			cognition.saves.flush(&"region_seed")
		world_seed = cognition.save_game.region_seed
	layout.generate(world_seed)
	var atmosphere := RegionAtmosphere.new()
	RegionTerrain.new().build(generated, layout, atmosphere.ground, art.detail)
	atmosphere.name = "Atmosphere"
	generated.add_child(atmosphere)
	art.atmosphere = atmosphere
	var town := RegionTown.new()
	town.art = art
	town.build(generated, not Engine.is_editor_hint(), layout)
	_build_forest(art)
	_spawn_enemies()
	atmosphere.set_minute(preview_hour * 60.0)
	if not Engine.is_editor_hint():
		atmosphere.add_outdoor_grade()
		for actor: Node2D in get_tree().get_nodes_in_group(&"actors"):
			if is_ancestor_of(actor) and not actor.has_node("ContactShade"):
				atmosphere.actor_contact(actor)
		var navigation_world := WorldNavigation.new()
		navigation_world.name = "WorldNavigation"
		generated.add_child(navigation_world)
		if town_life_enabled:
			var buildings := TownBuildings.new()
			buildings.name = "Buildings"
			buildings.seed_value = world_seed
			generated.add_child(buildings)
			var life := TownLife.new()
			life.name = "TownLife"
			generated.add_child(life)
		var player: Node2D = get_node("BasePlayer")
		player.world_space = &"outdoors"
		player.world_space_label = "Rekala"
		player.position = RegionLayout.PLAYER_SPAWN
		player.reset_physics_interpolation()
		var discovery := preload("res://game/world/region/wilderness_discovery.gd").new()
		discovery.name = "Discovery"
		generated.add_child(discovery)
		discovery.build(layout, player, get_node("/root/NpcCognition").saves, atmosphere)
		var camera: Camera2D = player.get_node("Camera2D")
		camera.limit_left = RegionLayout.BOUNDS.position.x * 8
		camera.limit_right = RegionLayout.BOUNDS.end.x * 8
		camera.limit_top = RegionLayout.BOUNDS.position.y * 8
		camera.limit_bottom = RegionLayout.BOUNDS.end.y * 8
		if audio_enabled:
			var audio := preload("res://game/audio/world_audio.gd").new()
			audio.name = "WorldAudio"
			audio.listener = player
			audio.area.layout = layout
			generated.add_child(audio)
		print("Rekala region: seed %s, %s trees, %s enemies" %
			[world_seed, layout.trees.size(), layout.enemies.size()])

func _build_forest(art: RegionArt) -> void:
	for tree: Dictionary in layout.trees:
		var cell: Vector2i = tree.cell
		var variation: int = absi(hash(cell))
		# Species follow the wetland's actual outline; a few dead snags break up willows.
		var prop_name: String = ["tree", "tree_fruit"][variation % 2]
		if RegionLayout.is_swamp(cell):
			prop_name = "willow"
			if variation % 7 == 0:
				prop_name = "snag" if variation % 2 == 0 else "snag_b"
		elif tree.kind < 2:
			prop_name = ["tree", "tree_fruit"][tree.kind]
		var prop: Sprite2D = art.prop(generated, prop_name, Vector2(cell * 8), variation % 2 == 1)
		# Slight tint differences keep dense stands from reading as one stamped tile.
		var shade: float = 0.92 + float(variation % 9) * 0.02
		prop.modulate = Color(shade, shade + 0.01 * float(variation % 3), shade)
		# Cool northern groves and warmer fruit woods south of the fields.
		if cell.y < -50:
			prop.modulate *= Color(0.78, 0.96, 1.15)
		elif cell.y > 55 and cell.x < 60:
			prop.modulate *= Color(1.16, 0.95, 0.79)
	for detail: Dictionary in layout.details:
		var sheet: String = RegionArt.SWAMP if detail.wet else RegionArt.PLAINS
		var region: Rect2i = WET_DETAILS[detail.kind] if detail.wet else DRY_DETAILS[detail.kind]
		var decoration: Sprite2D = art.decoration(generated, sheet, region, Vector2(detail.cell * 8))
		decoration.flip_h = absi(hash(detail.cell)) % 2 == 1
		if not detail.wet:
			decoration.material = art.atmosphere.grasses
	for item: Dictionary in layout.props:
		art.prop(generated, item.name, Vector2(item.cell * 8) + Vector2(4, 8), item.mirrored)
	for item: Dictionary in layout.cover:
		art.cover(generated, item.name, Vector2(item.cell * 8) + Vector2(4, 8), item.mirrored)

func _spawn_enemies() -> void:
	const ENEMY = preload("res://game/actors/npcs/base_npc.tscn")
	const DATA: Dictionary[StringName, NpcData] = {
		&"goblin": preload("res://game/resources/actors/enemies/goblin_npc_data.tres"),
		&"base_orc": preload("res://game/resources/actors/enemies/base_orc_npc_data.tres"),
		&"wild_orc": preload("res://game/resources/actors/enemies/wild_orc_npc_data.tres"),
		&"wolf": preload("res://game/resources/actors/enemies/wolf_npc_data.tres"),
		&"warg": preload("res://game/resources/actors/enemies/warg_npc_data.tres"),
		&"bat": preload("res://game/resources/actors/enemies/bat_npc_data.tres"),
		&"skeleton": preload("res://game/resources/actors/enemies/skeleton_npc_data.tres"),
		&"zombie": preload("res://game/resources/actors/enemies/zombie_npc_data.tres"),
	}
	var index: int = 0
	for spawn: Dictionary in layout.enemies:
		var species: StringName = spawn.species
		var data := DATA[species]
		var label: String = "Enemy%02d" % index
		index += 1
		if Engine.is_editor_hint():
			RegionArt.actor_preview(generated, data, Vector2(spawn.cell * 8), label)
			continue
		var npc: BaseNpc = ENEMY.instantiate()
		npc.name = label
		npc.npc_data = data.duplicate()
		npc.npc_data.roam_radius = 16.0
		npc.position = Vector2(spawn.cell * 8)
		npc.set_meta(&"site_id", spawn.site_id)
		npc.set_meta(&"slot", spawn.slot)
		npc.set_meta(&"species", species)
		generated.add_child(npc)
