extends SceneTree

## Real-scene smoke and collision checks. Never touches the player's save or providers.
const Discovery = preload("res://game/world/region/wilderness_discovery.gd")
const Treasure = preload("res://game/world/region/wilderness_treasure.gd")
var started: bool = false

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
	if _blocked(space, RegionLayout.PLAYER_SPAWN):
		failures.append("Player spawned inside an obstacle")
	for row: int in RegionLayout.BRIDGES:
		var left: int = world.layout.river_left_at(row)
		for x: int in range(left - 3, left + 13):
			if _blocked(space, Vector2(x * 8 + 4, row * 8 + 4)):
				failures.append("Bridge blocked at %s" % Vector2i(x, row))
		for y: int in [row * 8 - 10, row * 8 + 14, row * 8 + 20]:
			if not _blocked(space, Vector2((left + 4) * 8, y)):
				failures.append("Bridge side open at %s" % Vector2((left + 4) * 8, y))
	for home: Dictionary in RegionLayout.HOMES:
		if not _blocked(space, Vector2(home.cell * 8) + Vector2(0, -9)):
			failures.append("Missing house collision: %s" % home.job)
		# Household members spawn in up to two rows of three in front of the door.
		for member: int in range(6):
			var spawn := Vector2(home.cell * 8) + Vector2((member % 3 - 1) * 12, 24 + member / 3 * 12)
			if _blocked(space, spawn):
				failures.append("NPC spawned inside obstacle: %s at %s" % [home.job, spawn])
	if not _blocked(space, Vector2((world.layout.river_left_at(20) + 4) * 8, 164)):
		failures.append("Missing river collision")
	# A tree, the windmill base and the carpenter's sawhorse.
	for point: Vector2 in [Vector2(-336, -195), Vector2(409, -60), Vector2(148, -130)]:
		if not _blocked(space, point):
			failures.append("Prop footprint misses its visible base at %s" % point)
	var residents: int = TownPopulation.FOUNDERS.size() + TownPopulation.MEMBERS.size()
	if get_nodes_in_group("npc_observers").size() != residents:
		failures.append("Expected %s residents" % residents)
	if get_nodes_in_group("enemies").size() != 86:
		failures.append("Expected 86 enemies")
	var navigation: WorldNavigation = world.get_node("Region/WorldNavigation")
	for site: RegionLayout.Site in world.layout.sites.values():
		for role: StringName in site.anchors:
			var target := site.position_for(role)
			var route := navigation.outdoors.route(RegionLayout.PLAYER_SPAWN, target)
			if not navigation.outdoors.clear_at(target) or route.is_empty() or route[-1] != target:
				failures.append("Quest target unreachable: %s/%s" % [site.id, role])
	for guard: BaseNpc in get_nodes_in_group("enemies"):
		var site: RegionLayout.Site = world.layout.sites[guard.get_meta(&"site_id")]
		if site.roster[guard.get_meta(&"slot")] != guard.get_meta(&"species"):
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
			var path := navigation.route(RegionLayout.PLAYER_SPAWN, target.global_position)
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
	var targets: Array[Vector2] = [Vector2(424, -40), RegionTown.WELL + Vector2(0, 10)]
	for offset: Vector2 in RegionTown.STALL_OFFSETS:
		var foot: Vector2 = RegionLayout.TOWN_PLACES.market + offset
		targets.append(foot + Vector2(0, 10))
		targets.append(foot - Vector2(0, 16))
	for building: Dictionary in RegionLayout.HOMES + RegionLayout.PUBLIC_BUILDINGS:
		targets.append(Vector2(building.cell * 8) + Vector2(0, 8))
	for point: Vector2 in RegionLayout.TOWN_PLACES.values():
		targets.append(point)
	for garden: Rect2i in RegionTown.KITCHEN_BEDS:
		targets.append(Vector2(garden.get_center() * 8))
	for resident: String in cemetery.residents:
		targets.append(cemetery.plot_for(resident))
	for point: Vector2 in targets:
		var path := navigation.outdoors.route(RegionLayout.PLAYER_SPAWN, point)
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
	var buildings: Array[Dictionary] = []
	buildings.append_array(RegionLayout.HOMES)
	buildings.append_array(RegionLayout.PUBLIC_BUILDINGS)
	buildings.append_array(RegionLayout.OUTBUILDINGS)
	var walls: Array[Rect2] = []
	var dooryards: Dictionary[Vector2i, bool] = {}
	for building: Dictionary in buildings:
		var foot := Vector2(building.cell * 8)
		var half_width: float = 20 + int(building.extra) * 4
		var rect := Rect2(foot.x - half_width, foot.y - 48, half_width * 2, 48)
		for other: Rect2 in walls:
			if rect.grow(4).intersects(other):
				failures.append("Buildings touch at %s" % building.cell)
		walls.append(rect)
		for cell: Vector2i in paved:
			if rect.intersects(Rect2(cell * 8, Vector2(8, 8))):
				failures.append("Street under building at %s" % cell)
		if not RegionLayout.OUTBUILDINGS.has(building):
			for y: int in range(0, 4):
				for x: int in range(-3, 4):
					dooryards[building.cell + Vector2i(x, y)] = true
		var query := PhysicsShapeQueryParameters2D.new()
		var shape := RectangleShape2D.new()
		shape.size = rect.size - Vector2(2, 2)
		query.shape = shape
		query.transform = Transform2D(0, rect.get_center())
		query.collision_mask = 1
		for hit: Dictionary in space.intersect_shape(query, 8):
			var owner_node: Node = hit.collider.get_parent()
			if owner_node is Node2D and owner_node.global_position == foot:
				continue
			failures.append("%s clips into the building at %s" % [owner_node.name, building.cell])
	for cell: Vector2i in paved:
		if layout.is_road(cell) and RegionLayout.TOWN.has_point(cell) and not dooryards.has(cell) \
			and _blocked(space, Vector2(cell * 8) + Vector2(4, 4)):
			failures.append("Obstacle on a town street at %s" % cell)

func _check_detail_crops(failures: Array[String]) -> void:
	var region_script: GDScript = load("res://game/world/region/rekala_region.gd")
	for sheet: String in [RegionArt.PLAINS, RegionArt.SWAMP]:
		var texture: Texture2D = load(RegionArt.ROOT + sheet)
		var rectangles: Array[Rect2i] = region_script.WET_DETAILS if sheet == RegionArt.SWAMP else region_script.DRY_DETAILS
		_check_crops(texture.get_image(), rectangles, failures)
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
	var trees := 0
	for child: Node in preview.get_children():
		if child is AnimatedSprite2D and child.name.ends_with("Preview") \
				and not child.name.begins_with("Enemy") and child.is_visible_in_tree():
			residents += 1
		if child is Sprite2D and child.name.begins_with("Tree") and child.is_visible_in_tree():
			trees += 1
	if residents != TownPopulation.FOUNDERS.size() + TownPopulation.MEMBERS.size():
		failures.append("Region preview has %d residents" % residents)
	if trees == 0:
		failures.append("Region preview is missing trees")
	for index: int in RegionLayout.HOMES.size():
		var house := preview.get_node_or_null("House%d" % index) as Sprite2D
		if house == null or house.texture == null or not house.is_visible_in_tree():
			failures.append("Region preview is missing house %d" % index)
	if not get_nodes_in_group("npc_observers").is_empty() or not get_nodes_in_group("enemies").is_empty():
		failures.append("Region preview spawned live actors")
	preview.free()
