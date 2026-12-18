@tool
extends Node2D

## Add actors and scenery to the saved terrain once on scene load.
## Editor preview never reads or writes the player's save.
const WET_DETAILS: Array[Rect2i] = [Rect2i(8, 176, 16, 16), Rect2i(32, 176, 16, 16),
	Rect2i(56, 176, 16, 16), Rect2i(80, 176, 16, 16), Rect2i(112, 176, 16, 16)]
const DRY_DETAILS: Array[Rect2i] = [Rect2i(72, 32, 16, 32), Rect2i(88, 32, 16, 32),
	Rect2i(104, 32, 16, 32), Rect2i(120, 32, 16, 32), Rect2i(72, 64, 24, 16)]
@export_range(0.0, 24.0, 0.25) var preview_hour: float = 12.0:
	set(value):
		preview_hour = value
		if Engine.is_editor_hint() and is_instance_valid(region):
			var sky := region.get_node_or_null("Atmosphere") as RegionAtmosphere
			if sky != null:
				sky.set_minute(value * 60.0)
@export var town_life_enabled: bool = true
## Headless simulations advance independently of the real-time audio mixer.
var audio_enabled: bool = DisplayServer.get_name() != "headless"
var layout := RegionLayout.new()
@onready var region: Node2D = $Region

func _ready() -> void:
	layout.bind(region)
	var art := RegionArt.new()
	if not art.available():
		var warning := Label.new()
		warning.text = "World art missing. Run tools/art/import_world_packs.gd\nwith your owned Minifantasy ZIPs, then reopen Godot."
		warning.add_theme_font_size_override("font_size", 8)
		warning.position = Vector2(-110, -30)
		region.add_child(warning)
		push_error(warning.text)
		return
	var world_seed: int = 0
	if not Engine.is_editor_hint():
		var cognition: Node = get_node("/root/NpcCognition")
		if cognition.save_game.region_seed == 0:
			cognition.save_game.region_seed = randi_range(1, 2147483646)
			cognition.saves.flush(&"region_seed")
		world_seed = cognition.save_game.region_seed
	var atmosphere := RegionAtmosphere.new()
	if not Engine.is_editor_hint():
		for layer: TileMapLayer in [$Region/Ground, $Region/Paths, $Region/GroundDetails]:
			layer.material = atmosphere.ground
		$Region/Cobbles.material = art.detail
	for row: int in RegionLayout.BRIDGES:
		_build_bridge(region, row)
	_build_boundary(region)
	atmosphere.set_layout(layout)
	atmosphere.name = "Atmosphere"
	region.add_child(atmosphere)
	art.atmosphere = atmosphere
	var town := RegionTown.new()
	town.art = art
	town.build(region, not Engine.is_editor_hint(), layout)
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
		region.add_child(navigation_world)
		if town_life_enabled:
			var buildings := TownBuildings.new()
			buildings.name = "Buildings"
			buildings.seed_value = world_seed
			region.add_child(buildings)
			var life := TownLife.new()
			life.name = "TownLife"
			region.add_child(life)
		var player: Node2D = get_node("BasePlayer")
		player.world_space = &"outdoors"
		player.world_space_label = "Rekala"
		player.position = RegionLayout.PLAYER_SPAWN
		player.reset_physics_interpolation()
		var discovery := preload("res://game/world/region/wilderness_discovery.gd").new()
		discovery.name = "Discovery"
		region.add_child(discovery)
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
			region.add_child(audio)

func _build_forest(art: RegionArt) -> void:
	for tree: Dictionary in RegionLayout.SCENERY.trees:
		var cell: Vector2i = tree.cell
		var variation: int = absi(hash(cell))
		# Species follow the wetland's actual outline; a few dead snags break up willows.
		var prop_name: String = ["tree", "tree_fruit"][variation % 2]
		if tree.kind == 2:
			prop_name = "willow"
			if variation % 7 == 0:
				prop_name = "snag" if variation % 2 == 0 else "snag_b"
		elif tree.kind < 2:
			prop_name = ["tree", "tree_fruit"][tree.kind]
		var prop: Sprite2D = art.prop(region, prop_name, Vector2(cell * 8), variation % 2 == 1)
		# Slight tint differences keep dense stands from reading as one stamped tile.
		var shade: float = 0.92 + float(variation % 9) * 0.02
		prop.modulate = Color(shade, shade + 0.01 * float(variation % 3), shade)
		# Cool northern groves and warmer fruit woods south of the fields.
		if cell.y < -50:
			prop.modulate *= Color(0.78, 0.96, 1.15)
		elif cell.y > 55 and cell.x < 60:
			prop.modulate *= Color(1.16, 0.95, 0.79)
	for detail: Dictionary in RegionLayout.SCENERY.details:
		var sheet: String = RegionArt.SWAMP if detail.wet else RegionArt.PLAINS
		var frame: Rect2i = WET_DETAILS[detail.kind] if detail.wet else DRY_DETAILS[detail.kind]
		var decoration: Sprite2D = art.decoration(region, sheet, frame, Vector2(detail.cell * 8))
		decoration.flip_h = absi(hash(detail.cell)) % 2 == 1
		if not detail.wet:
			decoration.material = art.atmosphere.grasses
	for item: Dictionary in RegionLayout.SCENERY.props:
		art.prop(region, item.name, Vector2(item.cell * 8) + Vector2(4, 8), item.mirrored)
	for item: Dictionary in RegionLayout.SCENERY.cover:
		art.cover(region, item.name, Vector2(item.cell * 8) + Vector2(4, 8), item.mirrored)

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
			RegionArt.actor_preview(region, data, Vector2(spawn.cell * 8), label)
			continue
		var npc: BaseNpc = ENEMY.instantiate()
		npc.name = label
		npc.npc_data = data.duplicate()
		npc.npc_data.roam_radius = 16.0
		npc.position = Vector2(spawn.cell * 8)
		npc.set_meta(&"site_id", spawn.site_id)
		npc.set_meta(&"slot", spawn.slot)
		npc.set_meta(&"species", species)
		region.add_child(npc)

## The pack's arched stone bridge spans the 13-cell river corridor exactly. The deck is
## the three rows around `row`; the front parapet is drawn in front of walkers.
func _build_bridge(parent: Node2D, row: int) -> void:
	var left: int = RegionLayout.BRIDGES[row]
	var art := RegionArt.new()
	var origin := Vector2((left - 2) * 8, (row - 2) * 8)
	var bridge := Sprite2D.new()
	bridge.name = "Bridge%s" % row
	bridge.centered = false
	bridge.texture = art.texture(RegionArt.BRIDGE)
	bridge.region_enabled = true
	bridge.region_rect = Rect2(104, 8, 104, 48)
	bridge.position = origin
	bridge.z_index = -7
	parent.add_child(bridge)
	var parapet := Sprite2D.new()
	parapet.name = "Parapet%s" % row
	parapet.centered = false
	parapet.texture = bridge.texture
	parapet.region_enabled = true
	parapet.region_rect = Rect2(104, 32, 104, 8)
	parapet.position = origin + Vector2(0, 32)
	parapet.offset = Vector2(0, -8)
	parent.add_child(parapet)
	# The river barrier closes the rows beyond the deck; this closes the parapet itself.
	RegionArt.barrier(parent, Vector2((left + 4.5) * 8, row * 8 + 14), Vector2(72, 4))
	RegionArt.barrier(parent, Vector2((left + 4.5) * 8, row * 8 - 10), Vector2(72, 4))

func _build_boundary(parent: Node2D) -> void:
	var bounds := Rect2(RegionLayout.BOUNDS.position * 8, RegionLayout.BOUNDS.size * 8)
	RegionArt.barrier(parent, Vector2(bounds.position.x - 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(bounds.end.x + 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(0, bounds.position.y - 4), Vector2(bounds.size.x, 8))
	RegionArt.barrier(parent, Vector2(0, bounds.end.y + 4), Vector2(bounds.size.x, 8))
