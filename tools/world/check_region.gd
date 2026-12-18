extends SceneTree

## Real-scene smoke and collision checks. Never touches the player's save or providers.
const Discovery = preload("res://game/world/region/wilderness_discovery.gd")
const Treasure = preload("res://game/world/region/wilderness_treasure.gd")
var started: bool = false
var _spawn: Vector2

func _process(_delta: float) -> bool:
	if started: return false
	started = true
	_run()
	return false

func _run() -> void:
	var cognition: Node = root.get_node("NpcCognition")
	cognition.save_game.path = OS.get_temp_dir().path_join("arcadia-region-check-%s.json" % OS.get_process_id())
	cognition.save_game.region_seed = 274415
	cognition.save_game.dead_npcs.clear()
	cognition.save_game.treasures.clear()
	cognition.store.from_save_data(NpcMemoryStore.new().to_save_data())
	var failures: Array[String] = []
	_check_region_preview(failures)
	var world: Node2D = load("res://game/world/scenes/world.tscn").instantiate()
	world.town_life_enabled = false
	_spawn = world.get_node("BasePlayer").position
	# Simulate a saved artist edit before the world initializes.
	var ground: TileMapLayer = world.get_node("Region/Ground")
	var sample := Vector2i(-200, 15)
	var paint := Vector2i((ground.get_cell_atlas_coords(sample).x + 1) % 12, 15)
	ground.set_cell(sample, 0, paint)
	root.add_child(world)
	current_scene = world
	for actor: Node in get_nodes_in_group("npc_observers") + get_nodes_in_group("enemies"):
		actor.process_mode = Node.PROCESS_MODE_DISABLED
	world.get_node("BasePlayer").set_physics_process(false)
	world.get_node("BasePlayer/StateMachine").process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState2D = world.get_world_2d().direct_space_state
	if not world.get_node("UI").visible or not world.get_node("InventoryPanel").visible:
		failures.append("Gameplay HUD layers are hidden")
	if world.get_node("Region/Ground") != ground or ground.get_cell_atlas_coords(sample) != paint:
		failures.append("World startup replaced the painted ground")
	if _blocked(space, _spawn):
		failures.append("Player spawned inside an obstacle")
	for deck: Rect2i in world.layout.bridges:
		var left := deck.position.x
		var row := deck.position.y + 1
		for x: int in range(left - 3, left + 13):
			if _blocked(space, Vector2(x * 8 + 4, row * 8 + 4)):
				failures.append("Bridge blocked at %s" % Vector2i(x, row))
		for y: int in [row * 8 - 10, row * 8 + 14, row * 8 + 20]:
			if not _blocked(space, Vector2((left + 4) * 8, y)):
				failures.append("Bridge side open at %s" % Vector2((left + 4) * 8, y))
	for home: Dictionary in RegionLayout.HOMES:
		var foot: Vector2 = world.layout.entrances[home.job]
		if not _blocked(space, foot + Vector2(0, -9)):
			failures.append("Missing house collision: %s" % home.job)
	for marker: RegionLayout.ActorPlacement in world.layout.actors:
		if _blocked(space, marker.global_position):
			failures.append("Blocked spawn: %s" % marker.name)
	if not _blocked(space, Vector2((world.layout.river_left_at(20) + 4) * 8, 164)):
		failures.append("Missing river collision")
	for foot: Vector2 in world.layout.treetops:
		if not _blocked(space, foot - Vector2(0, 3)):
			failures.append("Tree collision missing at %s" % foot)
	for mill: AnimatedSprite2D in world.layout.mills:
		if not _blocked(space, mill.global_position - Vector2(0, 2)):
			failures.append("Windmill collision missing at %s" % mill.global_position)
	var residents: int = TownPopulation.FOUNDERS.size() + TownPopulation.MEMBERS.size()
	if get_nodes_in_group("npc_observers").size() != residents:
		failures.append("Expected %s residents" % residents)
	if get_nodes_in_group("enemies").size() != world.layout.enemies.size():
		failures.append("Enemy count differs from the placed spawns")
	var navigation: WorldNavigation = world.get_node("Region/WorldNavigation")
	for site: RegionLayout.Site in world.layout.sites.values():
		for role: StringName in site.anchors:
			var target := site.position_for(role)
			var route := navigation.outdoors.route(_spawn, target)
			if not navigation.outdoors.clear_at(target) or route.is_empty() or route[-1] != target:
				failures.append("Quest target unreachable: %s/%s" % [site.id, role])
	for guard: BaseNpc in get_nodes_in_group("enemies"):
		var site_id: StringName = guard.get_meta(&"site_id")
		var site: RegionLayout.Site = world.layout.sites.get(site_id)
		if site_id != &"" and (site == null or site.roster.get(guard.get_meta(&"slot")) \
				!= guard.get_meta(&"species")):
			failures.append("Wrong roster for %s" % guard.name)
		if not navigation.outdoors.clear_at(guard.global_position):
			failures.append("Blocked spawn: %s" % guard.name)
		var frames := guard.npc_data.sprite_frames
		for clip: StringName in [&"idle", &"walk", &"attack", &"hurt", &"die"]:
			if not frames.has_animation(clip) or frames.get_frame_count(clip) == 0:
				failures.append("Missing %s on %s" % [clip, guard.name])
	var enemy: BaseNpc = world.get_node("Region/Enemy27")
	var player: BasePlayer = world.get_node("BasePlayer")
	var west_gate := Vector2(RegionTown.FENCE_LEFT * 8, 32)
	if enemy.global_position.distance_to(west_gate) > 300:
		failures.append("First encounter is too far from the west town gate")
	for cell: Vector2i in [Vector2i(RegionTown.FENCE_LEFT, 4), Vector2i(0, RegionTown.FENCE_TOP),
		Vector2i(0, RegionTown.FENCE_BOTTOM)]:
		if _blocked(space, Vector2(cell * 8) + Vector2(4, 4)):
			failures.append("Town gate blocked at %s" % cell)
	player.global_position = enemy.global_position + Vector2(32, 0)
	await physics_frame
	if enemy.update_enemy_ai(0.016) != &"run":
		failures.append("Approach enemy does not chase a visible nearby player")
	_check_detail_crops(failures)
	_check_town_placement(world, space, failures)
	_check_town_routes(world, failures)
	await _check_treasure(world, navigation.outdoors, failures)
	print("Region physical checks: ", failures)
	world.queue_free()
	await process_frame
	DirAccess.remove_absolute(cognition.save_game.path)
	quit(0 if failures.is_empty() else 1)

func _check_treasure(world: Node2D, navigation: TownNavigation, failures: Array[String]) -> void:
	var player: BasePlayer = world.get_node("BasePlayer")
	var discovery: Discovery = world.get_node("Region/Discovery")
	var save: NpcWorldSave = root.get_node("NpcCognition").save_game
	var initial := player.max_health
	var dial: BuildingDoor = discovery.get_node("Dial_hare_well")
	await _interact(player, dial)
	if not discovery.tag.text.contains("tiles"):
		failures.append("Dial did not reveal a bearing")
	for id: StringName in world.layout.secrets:
		var cache: Treasure = discovery.get_node(NodePath(id))
		for target: Node2D in cache.get_children():
			var path := navigation.route(_spawn, target.global_position)
			if not navigation.clear_at(target.global_position) or path.is_empty() \
					or path[-1] != target.global_position:
				failures.append("Treasure unreachable at %s/%s" % [id, target.position])
		if cache.chest.locked:
			await _interact(player, cache.chest)
			if cache.chest.opened:
				failures.append("Bypassed guard lock at %s" % id)
			for guard: BaseNpc in get_nodes_in_group("enemies"):
				if guard.get_meta(&"site_id") == id:
					guard.died.emit()
			if cache.remaining != 0:
				failures.append("Guard lock did not release at %s" % id)
		if not cache.stones.is_empty():
			if cache.chest.visible:
				failures.append("Puzzle reward already visible at %s" % id)
			var ordered := cache.stones.duplicate()
			ordered.sort_custom(func(a: Treasure.Point, b: Treasure.Point) -> bool:
				return a.marks < b.marks)
			if cache.descending:
				ordered.reverse()
			await _interact(player, ordered[0])
			await _interact(player, ordered[2])
			if cache.progress != 0:
				failures.append("Wrong order did not reset %s" % id)
			for stone: Treasure.Point in ordered:
				await _interact(player, stone)
		await _interact(player, cache.chest)
		if not cache.chest.opened or cache.chest.can_interact(player):
			failures.append("Could not claim treasure once at %s" % id)
		if discovery.tag.size.x > 240:
			failures.append("Treasure feedback clipped at %s" % id)
	await _interact(player, dial)
	if discovery.tag.text != "All shards found!":
		failures.append("Dial still points to a claimed treasure")
	if player.max_health != initial + 4 or player.health != player.max_health:
		failures.append("Unexpected heart reward")
	var restored := NpcWorldSave.new()
	restored.path = save.path
	if restored.load_file() != OK or restored.treasures.size() != 16:
		failures.append("Treasure claims did not survive reload")

func _interact(player: BasePlayer, target: Node2D) -> void:
	player.position = target.global_position + Vector2(0, 5)
	player.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	Input.action_press(&"player_interact")
	await physics_frame
	Input.action_release(&"player_interact")
	await physics_frame

# An open door or gate can still be cut off by a fence further down the lane.
func _check_town_routes(world: Node2D, failures: Array[String]) -> void:
	var navigation: WorldNavigation = world.get_node("Region/WorldNavigation")
	var cemetery: TownCemetery = world.get_node("Region/Cemetery")
	var targets: Array[Vector2] = []
	for layer: TileMapLayer in world.layout.prop_layers:
		for cell: Vector2i in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data.get_custom_data("kind") == "well" and RegionLayout.TOWN.has_point(cell):
				var foot := layer.map_to_local(cell) + Vector2(data.get_custom_data("anchor"))
				targets.append(layer.to_global(foot) + Vector2(0, 10))
	for mill: AnimatedSprite2D in world.layout.mills:
		targets.append(mill.global_position + Vector2(0, 8))
	for stall: Sprite2D in world.layout.stalls.values():
		var foot := stall.global_position
		targets.append(foot + Vector2(0, 10))
		targets.append(foot - Vector2(0, 16))
	for foot: Vector2 in world.layout.entrances.values():
		targets.append(foot + Vector2(0, 8))
	for point: Vector2 in world.layout.town.values():
		targets.append(point)
	for garden: Rect2i in RegionTown.KITCHEN_BEDS:
		targets.append(Vector2(garden.get_center() * 8))
	for resident: String in cemetery.residents:
		targets.append(cemetery.plot_for(resident))
	for point: Vector2 in targets:
		var path := navigation.outdoors.route(_spawn, point)
		if path.is_empty() or path[-1].distance_to(point) > TownNavigation.CELL_SIZE:
			failures.append("Town route cannot reach %s" % point)

func _blocked(space: PhysicsDirectSpaceState2D, point: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 1
	return not space.intersect_point(query).is_empty()

## Buildings stand clear of streets, cobbles and each other; no prop, tree or fence clips
## into a building; and no obstacle stands on a street outside the dooryards, where signs
## and pots sit against the walls.
func _check_town_placement(world: Node2D, space: PhysicsDirectSpaceState2D,
		failures: Array[String]) -> void:
	var layout: RegionLayout = world.layout
	var paths: TileMapLayer = world.get_node("Region/Paths")
	var cobbles: TileMapLayer = world.get_node("Region/Cobbles")
	var paved: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in paths.get_used_cells():
		if layout.is_road(cell):
			paved[cell] = true
	for cell: Vector2i in cobbles.get_used_cells():
		paved[cell] = true
	var walls: Array[Rect2] = []
	var dooryards: Dictionary[Vector2i, bool] = {}
	var widths: Dictionary[Vector2, float] = {}
	for building: RegionLayout.ObjectScene in layout.objects:
		if building.surface == "buildings":
			var shape_node: CollisionShape2D = building.get_node("Base/CollisionShape2D")
			widths[building.global_position] = shape_node.shape.size.x
	for layer: TileMapLayer in layout.prop_layers:
		for cell: Vector2i in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data.get_collision_polygons_count(0) == 0:
				continue
			var foot := layer.to_global(layer.map_to_local(cell) + Vector2(data.get_custom_data("anchor")))
			if not _blocked(space, foot - Vector2(0, 2)):
				failures.append("Missing prop collision at %s" % foot)
			if layer.name == &"Outbuildings":
				var corners := data.get_collision_polygon_points(0, 0)
				widths[foot] = corners[1].x - corners[0].x
	for foot: Vector2 in widths:
		var cell_at_door := Vector2i(foot / 8.0)
		var half_width := widths[foot] / 2.0
		var rect := Rect2(foot.x - half_width, foot.y - 48, half_width * 2, 48)
		for other: Rect2 in walls:
			if rect.grow(4).intersects(other):
				failures.append("Buildings touch at %s" % cell_at_door)
		walls.append(rect)
		for cell: Vector2i in paved:
			if rect.intersects(Rect2(cell * 8, Vector2(8, 8))):
				failures.append("Street under building at %s" % cell)
		if layout.entrances.values().has(foot):
			for y: int in range(0, 4):
				for x: int in range(-3, 4):
					dooryards[cell_at_door + Vector2i(x, y)] = true
		var query := PhysicsShapeQueryParameters2D.new()
		var shape := RectangleShape2D.new()
		shape.size = rect.size - Vector2(2, 2)
		query.shape = shape
		query.transform = Transform2D(0, rect.get_center())
		query.collision_mask = 1
		for hit: Dictionary in space.intersect_shape(query, 8):
			if hit.collider == world.get_node("Region/Outbuildings"):
				continue
			var owner_node: Node = hit.collider.get_parent()
			if owner_node is Node2D and owner_node.global_position == foot:
				continue
			failures.append("%s clips into the building at %s" % [owner_node.name, cell_at_door])
	for cell: Vector2i in paved:
		if layout.is_road(cell) and RegionLayout.TOWN.has_point(cell) and not dooryards.has(cell) \
			and _blocked(space, Vector2(cell * 8) + Vector2(4, 4)):
			failures.append("Obstacle on a town street at %s" % cell)

func _check_detail_crops(failures: Array[String]) -> void:
	# Every catalogued prop and plant must be one whole sprite inside its region.
	var catalog: Array[Array] = []
	catalog.append_array(RegionArt.PROPS.values())
	catalog.append_array(RegionArt.GROUND_COVER.values())
	for entry: Array in catalog:
		var crop: Array[Rect2i] = [entry[1]]
		_check_crops(load(RegionArt.ROOT + String(entry[0])).get_image(), crop, failures)
	# Interior furniture and rugs too.
	for entry: Array in TownInteriorLayout.PROPS.values():
		var crop: Array[Rect2i] = [entry[1]]
		_check_crops(load(RegionArt.ROOT + String(entry[0])).get_image(), crop, failures)
	_check_crops(InteriorArt.ATLAS.get_image(), TownInteriorLayout.RUG_REGIONS, failures)

func _check_crops(image: Image, rectangles: Array[Rect2i], failures: Array[String]) -> void:
	for rect: Rect2i in rectangles:
		var cut: bool = false
		for y: int in range(rect.position.y, rect.end.y):
			cut = cut or _joined(image, Vector2i(rect.position.x, y), Vector2i.LEFT)
			cut = cut or _joined(image, Vector2i(rect.end.x - 1, y), Vector2i.RIGHT)
		for x: int in range(rect.position.x, rect.end.x):
			cut = cut or _joined(image, Vector2i(x, rect.position.y), Vector2i.UP)
			cut = cut or _joined(image, Vector2i(x, rect.end.y - 1), Vector2i.DOWN)
		if cut:
			failures.append("Detail atlas crop cuts a sprite: %s" % rect)

func _joined(image: Image, pixel: Vector2i, direction: Vector2i) -> bool:
	if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel + direction):
		return false
	return image.get_pixelv(pixel).a > 0.5 and image.get_pixelv(pixel + direction).a > 0.5

## Opening the terrain scene independently must show the same town without live AI.
func _check_region_preview(failures: Array[String]) -> void:
	var preview: Node2D = load("res://game/world/scenes/region.tscn").instantiate()
	root.add_child(preview)
	var residents := 0
	var woodland: TileMapLayer = preview.get_node("Woodland")
	for actor: RegionLayout.ActorPlacement in preview.layout.actors:
		if actor.owner != preview or actor.scene_file_path.is_empty():
			failures.append("Missing editable actor scene %s" % actor.name)
		if actor.species == "resident" and actor.is_visible_in_tree() and actor.sprite_frames:
			residents += 1
	for item: RegionLayout.ObjectScene in preview.layout.objects:
		if item.owner != preview or item.scene_file_path.is_empty() or not item.is_visible_in_tree() \
				or item.texture == null:
			failures.append("Missing editable object scene %s" % item.name)
	if residents != TownPopulation.FOUNDERS.size() + TownPopulation.MEMBERS.size():
		failures.append("Region preview has %d residents" % residents)
	if not woodland.is_visible_in_tree() or woodland.get_used_cells().is_empty():
		failures.append("Region preview is missing trees")
	for home: Dictionary in RegionLayout.HOMES:
		if not preview.layout.entrances.has(home.job):
			failures.append("Region is missing house %s" % home.job)
	if not get_nodes_in_group("npc_observers").is_empty() or not get_nodes_in_group("enemies").is_empty():
		failures.append("Region preview spawned live actors")
	preview.free()
