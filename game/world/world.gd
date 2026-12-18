extends Node2D

## The World scene owns gameplay services. Region can also be opened on its own.
const Region = preload("res://game/world/region/rekala_region.gd")

@export var town_life_enabled: bool = true
## Headless simulations advance independently of the real-time audio mixer.
var audio_enabled: bool = DisplayServer.get_name() != "headless"
var layout: RegionLayout
@onready var region: Region = $Region

func _enter_tree() -> void:
	# Suppress static previews before child nodes become ready.
	$Region.live = true

func _ready() -> void:
	$UI.show()
	$InventoryPanel.show()
	var cognition: Node = get_node("/root/NpcCognition")
	if cognition.save_game.region_seed == 0:
		cognition.save_game.region_seed = randi_range(1, 2147483646)
		cognition.saves.flush(&"region_seed")
	region.populate()
	layout = region.layout
	var atmosphere := region.atmosphere
	if atmosphere == null:
		return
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
		buildings.seed_value = cognition.save_game.region_seed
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
	discovery.build(layout, player, cognition.saves, atmosphere)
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
