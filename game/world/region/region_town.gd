@tool

class_name RegionTown
extends RefCounted

const PROCEDURAL_PROFILE: GDScript = preload("res://game/world/life/npc_procedural_profile.gd")
## Perimeter fence lines, in terrain cells.
const FENCE_TOP: int = -34
const FENCE_BOTTOM: int = 50
const FENCE_LEFT: int = -46
const FENCE_RIGHT: int = 56
const WELL := Vector2(40, 42)
const STALL_OFFSETS: Array[Vector2] = [Vector2(-18, -16), Vector2(14, -17), Vector2(46, -15)]
## Cemetery enclosure and the opening onto the burial lane.
const CEMETERY := Rect2i(-38, 28, 24, 22)
const CEMETERY_GATE: Array[int] = [44, 45, 46]
## Farm field (terrain cells), shared with the terrain's tilled ground.
const FIELD := Rect2i(36, 8, 20, 13)
## Narrow open strips step down the slope. Only the kitchen plots have full enclosures.
const GRAIN_BEDS: Array[Rect2i] = [
	Rect2i(34, -30, 4, 6), Rect2i(38, -32, 5, 6), Rect2i(43, -31, 4, 6),
	Rect2i(10, 37, 4, 6), Rect2i(14, 38, 5, 8), Rect2i(19, 40, 4, 8),
	Rect2i(26, 38, 4, 8), Rect2i(30, 36, 5, 8), Rect2i(35, 33, 5, 9),
	Rect2i(40, 32, 4, 8), Rect2i(44, 34, 5, 4),
]
const KITCHEN_BEDS: Array[Rect2i] = [
	Rect2i(-39, -29, 8, 5), Rect2i(-22, -32, 9, 6),
	Rect2i(-38, 9, 8, 7), Rect2i(18, 8, 8, 5),
	Rect2i(-28, -12, 7, 4), Rect2i(-18, -12, 5, 4),
	Rect2i(-37, 21, 8, 4),
]
const GARDENS: Array[Rect2i] = KITCHEN_BEDS + GRAIN_BEDS
## Each trade's shop sign, standing in its dooryard beside the door (side -1 left, 1 right),
## and its yard props. Yard offsets are pixels from the door, placed by hand into the gaps
## beside each house so no prop stands on a street or a wall.
const SIGNS: Dictionary[String, Array] = {
	"alchemist": ["sign_potion", -1], "jeweller": ["sign_jewels", -1],
	"tailor": ["sign_board", -1], "blacksmith": ["sign_smith", -1], "cooker": ["sign_tavern", 1],
	"carpenter": ["sign_board", -1], "dyer": ["sign_board", -1], "butcher": ["sign_board", -1],
	"furrier": ["signpost", -1], "watch_house": ["sign_watch", -1],
}
const YARDS: Dictionary[String, Array] = {
	"alchemist": [["pot_white", Vector2(36, -2)], ["pot_green", Vector2(36, -14)]],
	"jeweller": [["crate", Vector2(28, -4)]],
	"tailor": [["spinning_wheel", Vector2(40, -6)], ["crate", Vector2(42, 6)]],
	"blacksmith": [["furnace", Vector2(42, -4)], ["anvil", Vector2(62, -2)],
		["quench", Vector2(78, -4)]],
	"cooker": [["crate", Vector2(52, -4)], ["bucket", Vector2(52, -16)]],
	"carpenter": [["sawhorse", Vector2(52, -8)], ["log", Vector2(44, -28)]],
	"dyer": [["trough", Vector2(32, -4)], ["bucket", Vector2(30, 8)], ["milk_can", Vector2(40, 8)]],
	"butcher": [["chest", Vector2(32, -4)], ["bucket", Vector2(30, 6)]],
	"furrier": [["bales", Vector2(40, -6)], ["crate", Vector2(36, -24)]],
	"voss_house": [["pot_red", Vector2(36, -4)], ["pot_green", Vector2(36, -18)]],
	"watch_house": [["spear_rack", Vector2(32, -4)]],
	"rowan_farm": [["haystack", Vector2(56, 0)], ["trough", Vector2(52, 16)],
		["bales", Vector2(-64, -24)]],
}
## Vegetation follows the croft boundaries, leaving the fields and gate approaches open.
const COPSES: Array[Vector2i] = [
	Vector2i(-42, -24), Vector2i(-6, -24), Vector2i(31, -19), Vector2i(40, -22),
	Vector2i(59, 35), Vector2i(54, 39), Vector2i(7, 44), Vector2i(30, 47),
	Vector2i(18, 31), Vector2i(-4, 32), Vector2i(-44, 14), Vector2i(-42, 16),
	Vector2i(-43, -27), Vector2i(-41, -21), Vector2i(-43, -15), Vector2i(-41, -12),
	Vector2i(-30, -7), Vector2i(-28, -25), Vector2i(-9, -11), Vector2i(-6, -13),
	Vector2i(-27, -27), Vector2i(-10, -27), Vector2i(-10, -31),
	Vector2i(4, -15), Vector2i(20, -19), Vector2i(31, -17), Vector2i(34, -15),
	Vector2i(49, -27), Vector2i(50, -23), Vector2i(47, -10), Vector2i(44, -10),
	Vector2i(38, 0), Vector2i(41, 1), Vector2i(17, -8),
	Vector2i(-42, 12), Vector2i(-44, 19), Vector2i(-27, 21), Vector2i(-25, 23),
	Vector2i(-21, 26), Vector2i(-16, 26), Vector2i(-41, 32), Vector2i(-43, 37),
	Vector2i(-40, 45), Vector2i(-12, 49), Vector2i(-6, 49), Vector2i(-6, 33),
	Vector2i(6, 14), Vector2i(11, 11), Vector2i(16, 19), Vector2i(19, 17),
	Vector2i(6, 23), Vector2i(10, 23), Vector2i(8, 47), Vector2i(33, 48),
	Vector2i(54, 35), Vector2i(52, 33), Vector2i(54, 30), Vector2i(55, 47),
	Vector2i(-43, -9), Vector2i(-39, -10), Vector2i(-12, -28), Vector2i(-8, -28),
	Vector2i(-44, 30), Vector2i(-42, 42), Vector2i(-41, 47), Vector2i(-26, 21),
	Vector2i(8, 22), Vector2i(17, 16), Vector2i(13, 9), Vector2i(53, 42),
	Vector2i(40, -2), Vector2i(4, -18), Vector2i(51, -21), Vector2i(52, -19),
	Vector2i(-44, -30), Vector2i(-38, -33), Vector2i(-34, -32), Vector2i(-30, -32),
	Vector2i(-29, -29), Vector2i(-45, -21), Vector2i(-47, -17), Vector2i(-45, -12),
	Vector2i(-47, 13), Vector2i(-42, 23), Vector2i(-45, 25), Vector2i(-39, 26),
	Vector2i(-36, 27), Vector2i(-47, 34), Vector2i(-40, 36), Vector2i(-44, 45),
	Vector2i(-39, 49), Vector2i(-36, 51), Vector2i(-31, 51), Vector2i(-27, 51),
	Vector2i(-20, 51), Vector2i(-10, 47), Vector2i(11, 48), Vector2i(15, 50),
	Vector2i(29, 50), Vector2i(37, 45), Vector2i(42, 43), Vector2i(45, 41),
	Vector2i(47, 44), Vector2i(45, 48), Vector2i(50, 40), Vector2i(52, 45),
	Vector2i(51, 49), Vector2i(57, 44), Vector2i(58, 38), Vector2i(60, 33),
	Vector2i(54, 27), Vector2i(57, 25), Vector2i(32, -30), Vector2i(30, -30),
]
var art := RegionArt.new()

func build(parent: Node2D, spawn_actors: bool, layout: RegionLayout) -> void:
	var population := TownPopulation.new()
	var save: NpcWorldSave
	var npc_scene: PackedScene
	if spawn_actors:
		# Actor scripts depend on town layout constants. Loading the scene at
		# compile time would re-enter those scripts during standalone checks.
		npc_scene = load("res://game/actors/npcs/base_npc.tscn")
		save = parent.get_node("/root/NpcCognition").save_game
		population = save.population
	population.ensure_population(save.region_seed if save != null else 274415)
	var cemetery := TownCemetery.new()
	cemetery.name = "Cemetery"
	cemetery.residents.assign(population.people.keys())
	parent.add_child(cemetery)
	for index: int in range(RegionLayout.HOMES.size()):
		var home: Dictionary = RegionLayout.HOMES[index]
		var foot: Vector2 = Vector2(home.cell * 8)
		_house(parent, foot, index, layout)
		_workplace(parent, home.job, foot)
		var household: String = TownPopulation.FOUNDERS.get(home.job, home.job)
		var members: Array[String] = population.members_of(household)
		for member_index: int in range(members.size()):
			var id: String = members[member_index]
			var person: Dictionary = population.people[id]
			var data: NpcData
			if TownPopulation.FOUNDERS.values().has(id):
				data = load("res://game/resources/actors/humans/%s_npc_data.tres" % person.job).duplicate()
				data.sprite_frames = TownResidentArt.with_work(data.sprite_frames, person.job)
			else:
				data = NpcData.new()
				data.able_to_chat = true
				data.combat_layers = preload("res://game/resources/combat/combat_layers_default.tres")
				data.sprite_frames = TownResidentArt.frames_for(person)
				# Guards must be able to hold off a lone orc and, in pairs, a camp raid.
				data.max_health = 10 if person.job == "guard" else 3
				if person.job == "guard":
					data.attack_damage = 2
			data.profile = population.profile_for(id)
			data.roam_radius = 12.0
			var spawn := foot + Vector2((member_index % 3 - 1) * 12, 24 + (floori(member_index / 3.0)) * 12)
			if spawn_actors:
				if save.is_dead(StringName(id)):
					continue
				var temperament: Dictionary = save.life.personality_for(id, save.get_npc_seed())
				NpcTemperament.apply(data.profile, temperament)
				if not TownPopulation.FOUNDERS.values().has(id):
					PROCEDURAL_PROFILE.apply(data.profile, person, temperament)
				var npc: BaseNpc = npc_scene.instantiate()
				npc.name = id.to_pascal_case()
				npc.npc_data = data
				npc.position = spawn
				npc.add_to_group(&"town_residents")
				if person.job == "guard":
					npc.add_to_group(&"town_guards")
				parent.add_child(npc)
			else:
				RegionArt.actor_preview(parent, data, spawn, id)
	_square(parent)
	_farm(parent)
	_gardens(parent)
	_public_buildings(parent)
	_outbuildings(parent)
	_tavern(parent)
	_yards(parent)
	_churchyard(parent)
	_trees(parent)
	_fences(parent, layout)
	_greenery(parent, layout)

func _house(parent: Node2D, foot: Vector2, index: int, layout: RegionLayout) -> void:
	var home: Dictionary = RegionLayout.HOMES[index]
	_building(parent, home, "House%s" % index)
	# A potted plant by the door, on the side the shop sign leaves free.
	var job: String = home.job
	var side: int = -SIGNS[job][1] if SIGNS.has(job) else 1
	art.prop(parent, ["pot_red", "pot_green", "pot_white"][index % 3], foot + Vector2(side * 12, 6))
	# A flower bed at the wall corner, unless a street runs past it.
	var corner: Vector2 = foot + Vector2(-26.0 - home.extra * 4, -2.0)
	if not _on_road(layout, Vector2i((corner / 8.0).floor())):
		art.cover(parent, "flowers", corner)

func _building(parent: Node2D, building: Dictionary, label: String) -> void:
	var foot := Vector2(building.cell * 8)
	var slot: int = building.art
	var frame := Rect2i(slot % 6 * 96, floori(slot / 6.0) * 72, 96, 72)
	var base := Vector2(40 + building.extra * 8, 18)
	var house := art.village(parent, frame, foot, base)
	house.name = label
	if art.atmosphere != null and not RegionLayout.OUTBUILDINGS.has(building):
		art.atmosphere.windows(house)

# The schoolhouse: a long pale building with a notice board, and the children's play
# green across its lane.
func _public_buildings(parent: Node2D) -> void:
	for building: Dictionary in RegionLayout.PUBLIC_BUILDINGS:
		var foot := Vector2(building.cell * 8)
		var half_width: int = 20 + int(building.extra) * 4
		_building(parent, building, String(building.id).to_pascal_case())
		art.prop(parent, "sign_board", foot + Vector2(-half_width + 6, 3))
		art.prop(parent, "pot_white", foot + Vector2(half_width - 4, 6))
	var green: Vector2 = RegionLayout.TOWN_PLACES.playground
	art.prop(parent, "bales", green + Vector2(-8, -14))
	art.prop(parent, "bale", green + Vector2(26, 10))
	art.prop(parent, "hay_bale", green + Vector2(24, -12))
	for flowers: Vector2 in [Vector2(-8, -12), Vector2(20, -10), Vector2(-20, 22), Vector2(10, 26)]:
		art.cover(parent, "flowers", green + flowers)

func _outbuildings(parent: Node2D) -> void:
	for index: int in range(RegionLayout.OUTBUILDINGS.size()):
		var building: Dictionary = RegionLayout.OUTBUILDINGS[index]
		_building(parent, building, "Outbuilding%s" % index)

# The cook's house is Rekala's inn; its drinkers spill out onto the market place.
func _tavern(parent: Node2D) -> void:
	for home: Dictionary in RegionLayout.HOMES:
		if home.job != "cooker":
			continue
		var table: Vector2 = Vector2(home.cell * 8) + Vector2(-35, 26)
		art.prop(parent, "desk", table)
		art.prop(parent, "chair", table + Vector2(-12, 0))
		art.prop(parent, "chair", table + Vector2(12, 0), true)

func _workplace(parent: Node2D, job: String, foot: Vector2) -> void:
	if SIGNS.has(job):
		art.prop(parent, SIGNS[job][0], foot + Vector2(SIGNS[job][1] * 18, 13))
	for item: Array in YARDS.get(job, []):
		art.prop(parent, item[0], foot + item[1])

# Counters face the high street. Leave the well approach and south lane open.
func _square(parent: Node2D) -> void:
	art.prop(parent, "well", WELL)
	art.cover(parent, "flower_purple", Vector2(54, 46))
	art.cover(parent, "flowers", Vector2(66, 54))
	var market: Vector2 = RegionLayout.TOWN_PLACES.market
	var atlas: Image = RegionArt.REKALA.get_image()
	for index: int in STALL_OFFSETS.size():
		var foot := market + STALL_OFFSETS[index]
		var stall := art.village(parent, Rect2i(index * 32, 216, 32, 32), foot)
		stall.name = "MarketStall%d" % index
		var display := preload("res://game/world/region/market_display.gd").new()
		display.setup(stall, index, atlas)
		RegionArt.barrier(stall, Vector2(0, -4.5), Vector2(26, 9))
		if art.atmosphere != null:
			art.atmosphere.cast(stall, Vector2(26, 9))
		if index != 1 and art.atmosphere != null:
			# A hanging oil lamp just below the awning.
			art.village(stall, Rect2i(132, 220, 8, 8), Vector2(-12, -17))
			art.atmosphere.lamp(foot + Vector2(-12, -21), 35.0)
	art.prop(parent, "crate", market + Vector2(-35, -11))
	art.prop(parent, "bucket", market + Vector2(-27, -10))
	art.prop(parent, "milk_can", market + Vector2(53, -10))

func _gardens(parent: Node2D) -> void:
	var crops := TileMapLayer.new()
	crops.name = "Crops"
	crops.z_index = -3
	crops.tile_set = TileSet.new()
	crops.tile_set.tile_size = Vector2i(8, 8)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = RegionArt.REKALA
	atlas.texture_region_size = crops.tile_set.tile_size
	for x: int in range(56, 64):
		atlas.create_tile(Vector2i(x, 29))
	crops.tile_set.add_source(atlas, 0)
	if art.atmosphere != null:
		crops.material = art.atmosphere.crops
	parent.add_child(crops)
	var beds: Array[Rect2i] = [FIELD]
	beds.append_array(GARDENS)
	for index: int in range(beds.size()):
		var bed := beds[index]
		var grain: bool = bed == FIELD or GRAIN_BEDS.has(bed)
		for y: int in range(bed.position.y, bed.end.y):
			for x: int in range(bed.position.x, bed.end.x):
				var column: int = x - bed.position.x
				if column % 5 == 4 or (bed == FIELD and column in [9, 10, 11]):
					continue
				var crop: int = (index + floori(column / 5.0)) % 4
				if grain:
					crop = 4 + absi(hash(Vector2i(x, y))) % 4
				crops.set_cell(Vector2i(x, y), 0, Vector2i(56 + crop, 29))

func _farm(parent: Node2D) -> void:
	var mill := AnimatedSprite2D.new()
	mill.centered = false
	mill.position = Vector2(424, -48)
	mill.sprite_frames = SpriteFrames.new()
	var texture: Texture2D = load(RegionArt.ROOT + "Minifantasy_TownsIIWindmillFrames.png")
	var frame_size := Vector2(texture.get_width() / 8.0, texture.get_height())
	var used: Rect2i = texture.get_image().get_region(Rect2i(Vector2i.ZERO, frame_size)).get_used_rect()
	mill.offset = Vector2(-frame_size.x * 0.5, -used.end.y).round()
	for index: int in range(2):
		var frame := AtlasTexture.new()
		frame.atlas = texture
		frame.region = Rect2(Vector2(index * frame_size.x, 0), frame_size)
		mill.sprite_frames.add_frame(&"default", frame)
	mill.sprite_frames.set_animation_speed(&"default", 2.0)
	parent.add_child(mill)
	mill.play()
	if art.atmosphere != null:
		art.atmosphere.windmill(mill)
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var base := CollisionPolygon2D.new()
	base.polygon = PackedVector2Array([Vector2(-18, -18), Vector2(18, -18),
		Vector2(18, -7), Vector2(12, 0), Vector2(-12, 0), Vector2(-18, -7)])
	body.add_child(base)
	mill.add_child(body)
	art.prop(parent, "bales", Vector2(384, -48))
	art.prop(parent, "hay_bale", Vector2(465, -29))
	art.prop(parent, "scarecrow", Vector2(372, 118))
	art.prop(parent, "hay_bale", Vector2(364, 140))
	art.prop(parent, "hay_fork", Vector2(272, 152))
	art.prop(parent, "bale", Vector2(277, 183))
	art.prop(parent, "milk_can", Vector2(298, 187))
	# Reed beds follow the bend downstream, clear of the bridge and its approaches.
	for y: int in range(13, 46):
		if y % 9 in [0, 1, 5]:
			continue
		var bank: int = RegionLayout.river_left_at(y)
		var foot := Vector2((bank - 1) * 8 - y % 5, y * 8)
		art.cover(parent, "reeds" if y % 3 else "cattail", foot, y % 2 == 0)

func _trees(parent: Node2D) -> void:
	for cell: Vector2i in COPSES:
		var variant: int = absi(hash(cell))
		var foot := Vector2(cell * 8)
		art.prop(parent, "tree_fruit" if variant % 4 == 0 else "tree", foot, variant % 2 == 1)
		if variant % 3 != 0:
			_hedge(parent, foot + Vector2(-9, 3), variant)
	# Staggered fruit trees with a cart track along the downhill edge.
	for row: int in range(3):
		for column: int in range(7 - row):
			var x: int = 5 + column * 4 + row
			var y: int = -31 + row * 3 - mini(column, 3)
			var foot := Vector2(x, y) * 8 + Vector2(row, (x * 7) % 5)
			art.prop(parent, "tree_fruit", foot, column % 2 == 1)

func _hedge(parent: Node2D, foot: Vector2, variant: int) -> void:
	var frame := Rect2i(320 + (variant % 6) * 24, 216, 24, 16)
	var hedge := art.village(parent, frame, foot)
	hedge.z_index = -3
	if art.atmosphere != null:
		hedge.material = art.atmosphere.grasses

# Keep the six columns of reserved burial plots free. A flagstone walk follows the
# southern edge to the old markers, with a candle niche at the head of the plots.
func _churchyard(parent: Node2D) -> void:
	art.village(parent, Rect2i(144, 216, 32, 40), Vector2(-252, 237), Vector2(22, 7))
	for i: int in range(20):
		var foot := Vector2(-124 - i * 8, 378 - maxi(0, 3 - i) * 4 + i % 2)
		art.village(parent, Rect2i(176 + i % 4 * 8, 216, 8, 8), foot).z_index = -3
	# Trampled paths between rows stay visible as the graveyard fills over time.
	for row: int in range(5):
		for step: int in range(15):
			var foot := Vector2(-285 + step * 9, 260 + row * 24)
			if absi(hash(foot)) % 3 == 0:
				art.cover(parent, "pebble", foot)
			elif step % 3 != 1:
				art.cover(parent, "sprouts", foot)
	for x: int in range(-282, -180, 17):
		_hedge(parent, Vector2(x, 236), absi(x))
	for y: int in range(250, 374, 18):
		_hedge(parent, Vector2(-291, y), y)

func _yards(parent: Node2D) -> void:
	for foot: Vector2 in [Vector2(-77, -69), Vector2(208, -58), Vector2(-151, 119)]:
		art.village(parent, Rect2i(320, 232, 48, 24), foot)
	for foot: Vector2 in [Vector2(275, -103), Vector2(338, 206), Vector2(-326, 152)]:
		art.village(parent, Rect2i(368, 232, 40, 24), foot, Vector2(26, 7))
	for foot: Vector2 in [Vector2(26, -38), Vector2(27, -52), Vector2(-166, -154),
			Vector2(224, -132), Vector2(246, 112), Vector2(-180, 95)]:
		art.village(parent, Rect2i(408, 232, 16, 16), foot, Vector2(11, 6))
	for foot: Vector2 in [Vector2(-264, -193), Vector2(138, -161), Vector2(-65, 330),
			Vector2(-103, 70), Vector2(286, 204)]:
		art.firewood(parent, foot)

# Rails mark individual holdings. Short runs at the approaches give way to hedges
# and woodland instead of enclosing the whole village in a single regular boundary.
func _fences(parent: Node2D, layout: RegionLayout) -> void:
	var cells: Dictionary[Vector2i, bool] = {}
	RegionArt.fence_line(cells, Vector2i(-13, FENCE_TOP), Vector2i(-5, FENCE_TOP))
	RegionArt.fence_line(cells, Vector2i(3, FENCE_TOP), Vector2i(9, FENCE_TOP))
	RegionArt.fence_line(cells, Vector2i(-10, FENCE_BOTTOM), Vector2i(-3, FENCE_BOTTOM))
	RegionArt.fence_line(cells, Vector2i(4, 48), Vector2i(9, 48))
	RegionArt.fence_line(cells, Vector2i(FENCE_LEFT, -6), Vector2i(FENCE_LEFT, 10))
	RegionArt.fence_line(cells, Vector2i(FENCE_LEFT, -6), Vector2i(-45, -6))
	RegionArt.fence_line(cells, Vector2i(FENCE_LEFT, 10), Vector2i(-41, 10))
	RegionArt.fence_line(cells, Vector2i(FENCE_RIGHT, 7), Vector2i(FENCE_RIGHT, 22))
	# Keep the approach from the bridge open for the watch patrol and farm traffic.
	RegionArt.fence_line(cells, Vector2i(36, 7), Vector2i(41, 7))
	RegionArt.fence_line(cells, Vector2i(47, 7), Vector2i(FENCE_RIGHT, 7))
	RegionArt.fence_line(cells, Vector2i(18, 49), Vector2i(24, 49))
	RegionArt.fence_line(cells, Vector2i(34, 44), Vector2i(39, 44))
	RegionArt.fence_line(cells, Vector2i(44, 39), Vector2i(50, 39))
	var top_left := CEMETERY.position
	var bottom_right := CEMETERY.end - Vector2i.ONE
	RegionArt.fence_line(cells, top_left, Vector2i(bottom_right.x, top_left.y))
	RegionArt.fence_line(cells, top_left, Vector2i(top_left.x, bottom_right.y))
	RegionArt.fence_line(cells, Vector2i(bottom_right.x, top_left.y), bottom_right)
	RegionArt.fence_line(cells, Vector2i(FIELD.position.x - 1, FIELD.end.y + 1),
		Vector2i(FENCE_RIGHT, FIELD.end.y + 1))
	RegionArt.fence_line(cells, Vector2i(top_left.x, bottom_right.y), bottom_right)
	for row: int in CEMETERY_GATE:
		cells.erase(Vector2i(bottom_right.x, row))
	# Each kitchen garden has a two-rail gate in the middle of its southern side.
	for garden: Rect2i in KITCHEN_BEDS:
		var ring: Rect2i = garden.grow(1)
		var last: Vector2i = ring.end - Vector2i.ONE
		RegionArt.fence_line(cells, ring.position, Vector2i(last.x, ring.position.y))
		RegionArt.fence_line(cells, ring.position, Vector2i(ring.position.x, last.y))
		RegionArt.fence_line(cells, Vector2i(last.x, ring.position.y), last)
		RegionArt.fence_line(cells, Vector2i(ring.position.x, last.y), last)
		for x: int in range(ring.get_center().x - 1, ring.get_center().x + 1):
			cells.erase(Vector2i(x, last.y))
	for cell: Vector2i in cells.keys():
		if cell.x >= RegionLayout.river_left_at(cell.y) - 2 or layout.roads.has(cell):
			cells.erase(cell)
	art.fence(parent, cells)
	# Broken hedgerows along plot lines, with gaps at rails that form gates.
	for cell: Vector2i in cells:
		var variant: int = absi(hash(cell))
		if variant % 5 > 1 or _on_road(layout, cell):
			continue
		var along := Vector2i.RIGHT if cells.has(cell + Vector2i.RIGHT) else Vector2i.DOWN
		if not cells.has(cell - along) or not cells.has(cell + along):
			continue
		_hedge(parent, Vector2(cell * 8) + Vector2(4, 6), floori(variant / 5.0))
	_gate_markers(parent, cells)

func _gate_markers(parent: Node2D, cells: Dictionary[Vector2i, bool]) -> void:
	# Lamps sit directly on fence terminals without narrowing the opening.
	for cell: Vector2i in cells:
		var gate: bool = (cell.x == FENCE_LEFT and absi(cell.y - 4) <= 5) \
			or (cell.y == FENCE_TOP and absi(cell.x) <= 6) \
			or (cell.y in [48, FENCE_BOTTOM] and absi(cell.x) <= 5) \
			or (cell.x == CEMETERY.end.x - 1 and absi(cell.y - 45) <= 2)
		if not gate:
			continue
		var neighbours: int = 0
		for delta: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			neighbours += int(cells.has(cell + delta))
		if neighbours == 1:
			var foot := Vector2(cell * 8) + Vector2(4, 8)
			art.village(parent, Rect2i(128, 216, 16, 24), foot)
			if art.atmosphere != null:
				art.atmosphere.lamp(foot - Vector2(0, 15), 48.0)

func _on_road(layout: RegionLayout, cell: Vector2i) -> bool:
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			if layout.roads.has(cell + Vector2i(x, y)):
				return true
	return false

# Small patches of grass and flowers break up the open lawns between houses. The town
# is authored, so its planting uses a fixed generator rather than the region seed.
func _greenery(parent: Node2D, layout: RegionLayout) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7151
	var names: Array[String] = ["sprouts", "sprouts", "weeds", "flower_red", "flower_purple",
		"flower_white", "flowers", "daisy", "weeds", "reeds"]
	var stone: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in layout.stone:
		stone[cell] = true
	var town := RegionLayout.TOWN
	for y: int in range(town.position.y + 2, town.end.y - 1):
		for x: int in range(town.position.x + 2, town.end.x - 1):
			if rng.randf() > 0.041:
				continue
			var first: String = names[rng.randi() % names.size()]
			for index: int in range(rng.randi_range(2, 5)):
				var cell := Vector2i(x + rng.randi_range(-2, 2), y + rng.randi_range(-1, 1))
				if _on_road(layout, cell) or stone.has(cell) or FIELD.grow(1).has_point(cell) \
					or _in_garden(cell):
					continue
				if _near_home(cell) or cell.x >= RegionLayout.river_left_at(cell.y) - 3:
					continue
				var plant: String = first if rng.randf() < 0.7 else names[rng.randi() % names.size()]
				art.cover(parent, plant, Vector2(cell * 8) + Vector2(4, 8), rng.randf() < 0.5)

func _near_home(cell: Vector2i) -> bool:
	for home: Dictionary in RegionLayout.HOMES:
		var offset: Vector2i = cell - home.cell
		if absi(offset.x) <= 4 and offset.y >= -5 and offset.y <= 1:
			return true
	return false

func _in_garden(cell: Vector2i) -> bool:
	for garden: Rect2i in GARDENS:
		if garden.grow(1).has_point(cell):
			return true
	return false
