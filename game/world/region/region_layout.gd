@tool

class_name RegionLayout
extends RefCounted

## Seeded placement data, independent of rendering and the scene tree.
## Coordinates are 8-pixel terrain cells. Town and landmarks are authored and stable.
const Site = preload("res://game/world/region/wilderness_site.gd")
const RAIDERS: Array[StringName] = [&"goblin", &"base_orc", &"wild_orc"]
const BOUNDS := Rect2i(-216, -170, 432, 340)
const INNER := Rect2i(-152, -120, 304, 240)
const TOWN := Rect2i(-48, -36, 106, 88)
const PLAYER_SPAWN := Vector2(-112, 24)
const RIVER_LEFT: int = 61
const BRIDGES: Array[int] = [-68, 4, 76, -137, 137]
## Every town building is placed by hand around the winding streets below. `cell` is the
## door: the walls stand on the six rows above it and the dooryard on the four below.
## `extra` widens the footprint by that many 8 px columns. Art slots are in rekala.png.
const HOMES: Array[Dictionary] = [
	{"job": "alchemist", "cell": Vector2i(-14, -1), "art": 0, "extra": 2},
	{"job": "jeweller", "cell": Vector2i(-6, -4), "art": 1, "extra": 0},
	{"job": "tailor", "cell": Vector2i(-25, -1), "art": 2, "extra": 2},
	{"job": "blacksmith", "cell": Vector2i(-31, -17), "art": 3, "extra": 2},
	{"job": "cooker", "cell": Vector2i(10, -4), "art": 4, "extra": 6},
	{"job": "carpenter", "cell": Vector2i(12, -15), "art": 5, "extra": 2},
	{"job": "dyer", "cell": Vector2i(30, -1), "art": 6, "extra": 0},
	{"job": "butcher", "cell": Vector2i(21, -2), "art": 7, "extra": 0},
	{"job": "furrier", "cell": Vector2i(24, -16), "art": 8, "extra": 0},
	{"job": "voss_house", "cell": Vector2i(-16, -18), "art": 9, "extra": 2},
	{"job": "watch_house", "cell": Vector2i(-40, 0), "art": 10, "extra": 2},
	{"job": "rowan_farm", "cell": Vector2i(26, 25), "art": 11, "extra": 4},
]
## Public buildings with an enterable interior but no household, placed like homes.
const PUBLIC_BUILDINGS: Array[Dictionary] = [
	{"id": "school", "cell": Vector2i(-11, 19), "label": "the schoolhouse", "art": 12, "extra": 4},
]
## Houses seen from behind, barns and stores: solid walls without a door, so they need no
## interior. They fill the spaces between the yards the way old towns grew.
const OUTBUILDINGS: Array[Dictionary] = [
	{"cell": Vector2i(-17, 12), "art": 13, "extra": 0},
	{"cell": Vector2i(32, 12), "art": 14, "extra": 2},
	{"cell": Vector2i(9, 29), "art": 15, "extra": 0},
	{"cell": Vector2i(-6, 40), "art": 16, "extra": 2},
	{"cell": Vector2i(45, -17), "art": 17, "extra": 2},
]
## Old towns grew along their tracks: the high street bends through the market place,
## and back lanes wander between the yards. Points are cells; radius 2 for the through
## roads, 1 for lanes. The through roads outside the fence are generated separately.
const TOWN_STREETS: Array[Dictionary] = [
	{"radius": 2, "points": [Vector2i(-48, 4), Vector2i(-42, 4), Vector2i(-35, 3), Vector2i(-29, 5),
		Vector2i(-19, 2), Vector2i(-11, 3)]},
	{"radius": 2, "points": [Vector2i(8, 2), Vector2i(17, 0), Vector2i(26, 1), Vector2i(35, 3),
		Vector2i(40, 4), Vector2i(47, 3), Vector2i(57, 4)]},
	{"radius": 2, "points": [Vector2i(-1, -3), Vector2i(1, -11), Vector2i(-1, -19),
		Vector2i(-3, -27), Vector2i(0, -36)]},
	{"radius": 2, "points": [Vector2i(-2, 9), Vector2i(-3, 14), Vector2i(-3, 20),
		Vector2i(0, 25), Vector2i(3, 30), Vector2i(3, 35),
		Vector2i(3, 40), Vector2i(1, 46), Vector2i(0, 51)]},
	{"radius": 1, "points": [Vector2i(-1, -19), Vector2i(-10, -18), Vector2i(-19, -15),
		Vector2i(-28, -16), Vector2i(-36, -13), Vector2i(-34, -5), Vector2i(-33, 2)]},
	{"radius": 1, "points": [Vector2i(1, -12), Vector2i(8, -13), Vector2i(18, -14),
		Vector2i(27, -13), Vector2i(34, -9), Vector2i(42, -6), Vector2i(46, -1), Vector2i(46, 3)]},
	{"radius": 1, "points": [Vector2i(-22, 3), Vector2i(-25, 10), Vector2i(-23, 17),
		Vector2i(-15, 21), Vector2i(-6, 21), Vector2i(-3, 20)]},
	{"radius": 1, "points": [Vector2i(4, 6), Vector2i(7, 10), Vector2i(10, 15), Vector2i(13, 22),
		Vector2i(16, 27), Vector2i(24, 28), Vector2i(32, 28)]},
	{"radius": 1, "points": [Vector2i(-15, 45), Vector2i(-8, 43), Vector2i(2, 42)]},
	# Mill approach, orchard track and the farm lane between the barns and long strips.
	{"radius": 1, "points": [Vector2i(46, 0), Vector2i(50, -3), Vector2i(53, -4)]},
	{"radius": 1, "points": [Vector2i(-2, -23), Vector2i(7, -23), Vector2i(16, -25),
		Vector2i(24, -25), Vector2i(31, -23), Vector2i(36, -19), Vector2i(39, -11), Vector2i(39, -7)]},
	{"radius": 1, "points": [Vector2i(38, -15), Vector2i(43, -14), Vector2i(46, -15)]},
	{"radius": 1, "points": [Vector2i(31, 28), Vector2i(36, 27), Vector2i(42, 29),
		Vector2i(47, 26), Vector2i(48, 23)]},
	{"radius": 1, "points": [Vector2i(35, 27), Vector2i(32, 32), Vector2i(23, 36),
		Vector2i(15, 35), Vector2i(9, 32), Vector2i(3, 33)]},
	{"radius": 1, "points": [Vector2i(-10, 43), Vector2i(-12, 40), Vector2i(-12, 32),
		Vector2i(-8, 28), Vector2i(-2, 24)]},
	{"radius": 1, "points": [Vector2i(-35, -11), Vector2i(-37, -17), Vector2i(-38, -22)]},
	{"radius": 1, "points": [Vector2i(-24, 16), Vector2i(-30, 18), Vector2i(-35, 18)]},
]
## The irregular cobbled market place, as overlapping discs: Vector3i(x, y, radius).
const PLAZA: Array[Vector3i] = [Vector3i(-4, 3, 6), Vector3i(3, 2, 5),
	Vector3i(-4, 7, 4), Vector3i(2, 6, 4)]
## Outdoor gathering points for town life, in pixels.
const TOWN_PLACES: Dictionary[String, Vector2] = {
	"square": Vector2(16, 48),
	"market": Vector2(-30, 40),
	"garden": Vector2(320, 104),
	"playground": Vector2(-80, 216),
	"patrol_west": Vector2(-320, 32),
	"patrol_north": Vector2(-16, -232),
	"patrol_east": Vector2(392, 32),
	"patrol_south": Vector2(8, 304),
}
const CAMPS: Array[Vector2i] = [Vector2i(-110, -70), Vector2i(-70, -45),
	Vector2i(-100, 56), Vector2i(-48, 83), Vector2i(19, -86),
	Vector2i(108, -70), Vector2i(118, -22), Vector2i(105, 67), Vector2i(23, 84)]
const APPROACH_CAMPS: Array[Vector2i] = [Vector2i(-68, 4), Vector2i(-2, -54),
	Vector2i(83, 4), Vector2i(-2, 68)]
const DRY_PROPS: Array[String] = ["boulder", "boulder", "stump", "stump", "log", "log_b",
	"menhir", "standing_stone", "standing_stone_b", "standing_stone_c"]
const NORTH_PROPS: Array[String] = ["menhir", "standing_stone_b", "boulder", "stone_slim", "snag"]
const SOUTH_PROPS: Array[String] = ["stump", "log", "log_b", "boulder_mossy", "stump"]
const WET_PROPS: Array[String] = ["boulder_mossy", "stump", "log", "snag", "snag_b", "log_b"]

var region_seed: int
var roads: Dictionary[Vector2i, bool] = {}
var stone: Array[Vector2i] = []
var trees: Array[Dictionary] = []
var details: Array[Dictionary] = []
## Colliding forest props (rocks, logs, stumps): {"cell", "name"}.
var props: Array[Dictionary] = []
## Ground cover without collision: {"cell", "name", "mirrored"}.
var cover: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var secrets: Dictionary[StringName, Dictionary] = {}
var trail_marks: Array[Vector2i] = []
var sites: Dictionary[StringName, Site] = {}
var _clearings: Dictionary[Vector2i, bool] = {}
var _paths: Dictionary[Vector2i, bool] = {}

func generate(value: int) -> void:
	region_seed = value
	_rng.seed = value
	roads.clear()
	stone.clear()
	trees.clear()
	details.clear()
	props.clear()
	cover.clear()
	enemies.clear()
	sites.clear()
	secrets.clear()
	trail_marks.clear()
	_clearings.clear()
	_paths.clear()
	# Connected loops with three permanent river crossings. Inside the fence the through
	# roads give way to the town's own streets, which meet them at the four gates.
	_road([Vector2i(-145, 4), Vector2i(145, 4)], 2, true)
	_road([Vector2i(0, -113), Vector2i(0, 111)], 2, true)
	_road([Vector2i(-110, 4), Vector2i(-110, -70), Vector2i(-42, -68),
		Vector2i(108, -68), Vector2i(108, 4)], 1)
	_road([Vector2i(-100, 4), Vector2i(-100, 56), Vector2i(-48, 76),
		Vector2i(105, 76), Vector2i(108, 4)], 1)
	for street: Dictionary in TOWN_STREETS:
		var points: Array[Vector2i] = []
		points.assign(street.points)
		_street(points, street.radius)
	for home: Dictionary in HOMES:
		_dooryard(home.cell)
	for building: Dictionary in PUBLIC_BUILDINGS:
		_dooryard(building.cell)
	var packs: Dictionary[Vector2i, Array] = {}
	for camp: Vector2i in CAMPS:
		var closest := Vector2i.ZERO
		var distance: float = INF
		for cell: Vector2i in roads:
			var next: float = Vector2(cell - camp).length_squared()
			if next < distance:
				distance = next
				closest = cell
		_road([closest, camp], 1)
		_disc(camp, 6)
		var raiders: Array[StringName] = []
		for index: int in range(3):
			raiders.append(RAIDERS[_rng.randi_range(0, 2)])
		packs[camp] = raiders
	# Small encounters are visible soon after leaving each town approach.
	# Their enemy types are fixed, independent of the forest seed.
	for camp: Vector2i in APPROACH_CAMPS:
		_disc(camp, 5)
		var entrance := Vector2i(camp.x, 4) if camp.x in [-68, 83] else Vector2i(0, camp.y)
		_road([camp, entrance], 1)
		packs[camp] = RAIDERS.slice(0, 2)
	for disc: Vector3i in PLAZA:
		for y: int in range(-disc.z, disc.z + 1):
			for x: int in range(-disc.z, disc.z + 1):
				var cell := Vector2i(disc.x + x, disc.y + y)
				if x * x + y * y <= disc.z * disc.z + 2 and not stone.has(cell):
					stone.append(cell)
	var noise := FastNoiseLite.new()
	noise.seed = value
	noise.frequency = 0.055
	for y: int in range(INNER.position.y + 2, INNER.end.y - 2, 3):
		for x: int in range(INNER.position.x + 2, INNER.end.x - 2, 3):
			var cell := Vector2i(x, y) + Vector2i(_rng.randi_range(-1, 1), _rng.randi_range(-1, 1))
			if is_reserved(cell, 3):
				continue
			var wet: bool = cell.x > 74 and cell.y > 30
			var density: float = 0.66 + noise.get_noise_2d(x, y) * 0.7
			if _rng.randf() < density:
				trees.append({"cell": cell, "kind": 2 if wet else _rng.randi_range(0, 1)})
			elif _rng.randf() < 0.65:
				details.append({"cell": cell, "kind": _rng.randi_range(0, 4), "wet": wet})
	_wilderness(packs)
	_outer_woods(value)
	_scatter(value)

## Carve additional routes only after sampling the old forest. The same seed
## retains its original trees everywhere outside the new rights of way.
func _wilderness(packs: Dictionary[Vector2i, Array]) -> void:
	_road([Vector2i(-110, -70), Vector2i(-132, -94), Vector2i(-63, -99),
		Vector2i(0, -96), Vector2i(19, -86), Vector2i(41, -102), Vector2i(40, -68)], 1)
	_road([Vector2i(-132, -94), Vector2i(-135, -31), Vector2i(-135, 4),
		Vector2i(-130, 37), Vector2i(-118, 94), Vector2i(-48, 83)], 1)
	_road([Vector2i(-100, 56), Vector2i(-118, 94)], 1)
	_road([Vector2i(-70, -45), Vector2i(-82, -16), Vector2i(-82, 4)], 1)
	_road([Vector2i(-48, 83), Vector2i(-18, 102), Vector2i(0, 102),
		Vector2i(44, 99), Vector2i(44, 76)], 1)
	_road([Vector2i(85, -68), Vector2i(91, -99), Vector2i(132, -87),
		Vector2i(118, -22), Vector2i(134, 4), Vector2i(134, 40),
		Vector2i(127, 99), Vector2i(87, 94), Vector2i(87, 76)], 1)
	_road([Vector2i(105, 67), Vector2i(134, 40)], 1)

	# Retain the original enemy order and seeded types at the thirteen old sites.
	_site("cinder_keep", "Cinder Keep", "forge", CAMPS[0], packs[CAMPS[0]])
	_site("split_oak", "Split Oak", "logging", CAMPS[1], packs[CAMPS[1]])
	_site("west_fold", "West Fold", "farm", CAMPS[2], packs[CAMPS[2]])
	_site("broken_arch", "Broken Arch", "ruins", CAMPS[3], packs[CAMPS[3]])
	_site("sun_stones", "Sun Stones", "shrine", CAMPS[4], packs[CAMPS[4]])
	_site("east_watch", "East Watch", "watch", CAMPS[5], packs[CAMPS[5]])
	_site("red_hollow", "Red Hollow", "den", CAMPS[6], packs[CAMPS[6]])
	_site("fen_hideout", "Fen Hideout", "marsh", CAMPS[7], packs[CAMPS[7]])
	_site("ash_pit", "Ash Pit", "forge", CAMPS[8], packs[CAMPS[8]])
	_site("west_toll", "West Toll", "watch", APPROACH_CAMPS[0], packs[APPROACH_CAMPS[0]])
	_site("north_works", "North Works", "logging", APPROACH_CAMPS[1], packs[APPROACH_CAMPS[1]])
	_site("east_toll", "East Toll", "watch", APPROACH_CAMPS[2], packs[APPROACH_CAMPS[2]])
	_site("south_fold", "South Fold", "farm", APPROACH_CAMPS[3], packs[APPROACH_CAMPS[3]])

	_site("wolf_crag", "Wolf Crag", "den", Vector2i(-132, -94), ["wolf", "warg", "wolf"])
	_site("lost_choir", "Lost Choir", "ruins", Vector2i(-63, -99), ["bat", "skeleton", "bat"])
	_site("high_spring", "High Spring", "spring", Vector2i(41, -102))
	_site("howling_bend", "Howling Bend", "den", Vector2i(-135, -31), ["wolf", "wolf"])
	_site("sawyers_rest", "Sawyer’s Rest", "logging", Vector2i(-82, -16), ["bat", "bat"])
	_site("empty_byre", "Empty Byre", "farm", Vector2i(-130, 37), ["zombie", "wolf"])
	_site("low_barrow", "Low Barrow", "barrow", Vector2i(-118, 94),
		["skeleton", "zombie", "skeleton"])
	_site("hare_well", "Hare Well", "spring", Vector2i(-18, 102))
	_site("last_post", "Last Post", "watch", Vector2i(44, 99), ["skeleton", "skeleton"])
	_site("moon_ring", "Moon Ring", "shrine", Vector2i(91, -99), ["bat", "warg", "bat"])
	_site("dire_fell", "Dire Fell", "den", Vector2i(132, -87), ["wolf", "warg", "warg"])
	_site("rush_graves", "Rush Graves", "barrow", Vector2i(134, 40), ["zombie", "bat", "zombie"])
	_site("mire_end", "Mire End", "marsh", Vector2i(127, 99), ["zombie", "warg", "zombie"])
	_site("reed_bank", "Reed Bank", "marsh", Vector2i(87, 94), ["bat", "zombie"])

	_frontier()
	trees = trees.filter(func(tree: Dictionary) -> bool: return not is_reserved(tree.cell, 3))
	details = details.filter(func(item: Dictionary) -> bool: return not is_reserved(item.cell, 3))
	for site: Site in sites.values():
		site.dress(self)

# Start a separate forest stream beyond the old boundary so expanding the
# region doesn't reshuffle the inner woods or the original raider packs.
func _outer_woods(value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([value, "outer_woods"])
	var groves := FastNoiseLite.new()
	groves.seed = value
	groves.frequency = 0.036
	for y: int in range(BOUNDS.position.y + 3, BOUNDS.end.y - 2, 4):
		for x: int in range(BOUNDS.position.x + 3, BOUNDS.end.x - 2, 4):
			var cell := Vector2i(x + rng.randi_range(-1, 1), y + rng.randi_range(-1, 1))
			if INNER.grow(1).has_point(cell) or is_reserved(cell, 3):
				continue
			var wet := is_swamp(cell)
			if rng.randf() < 0.59 + groves.get_noise_2d(x, y) * 0.95:
				trees.append({"cell": cell, "kind": 2 if wet else rng.randi_range(0, 1)})
			else:
				details.append({"cell": cell, "kind": rng.randi_range(0, 4), "wet": wet})

func _frontier() -> void:
	_road([Vector2i(-135, 4), Vector2i(-190, 4), Vector2i(-189, -63),
		Vector2i(-177, -137), Vector2i(-86, -143), Vector2i(0, -137),
		Vector2i(42, -137), Vector2i(98, -137), Vector2i(175, -138),
		Vector2i(186, -66), Vector2i(186, 4), Vector2i(134, 4)], 1)
	_road([Vector2i(-190, 4), Vector2i(-185, 71), Vector2i(-166, 141),
		Vector2i(-91, 139), Vector2i(0, 137), Vector2i(45, 137), Vector2i(96, 137),
		Vector2i(180, 138), Vector2i(186, 68), Vector2i(186, 4)], 1)
	_road([Vector2i(0, -96), Vector2i(0, -137)], 2)
	_road([Vector2i(0, 102), Vector2i(0, 137)], 2)
	_road([Vector2i(-132, -94), Vector2i(-177, -137)], 1)
	_road([Vector2i(-118, 94), Vector2i(-166, 141)], 1)
	_road([Vector2i(132, -87), Vector2i(175, -138)], 1)
	_road([Vector2i(127, 99), Vector2i(180, 138)], 1)
	_site("iron_pass", "Iron Pass", "forge", Vector2i(-177, -137), ["wild_orc", "base_orc"])
	_site("white_stairs", "White Stairs", "ruins", Vector2i(-86, -143), ["bat", "skeleton"])
	_site("ice_watch", "Ice Watch", "watch", Vector2i(0, -137), ["skeleton", "skeleton"])
	_site("owl_court", "Owl Court", "shrine", Vector2i(98, -137))
	_site("last_light", "Last Light", "barrow", Vector2i(175, -138), ["skeleton", "zombie"])
	_site("high_fang", "High Fang", "den", Vector2i(186, -66), ["warg", "wolf"])
	_site("reed_gate", "Reed Gate", "marsh", Vector2i(186, 68), ["bat", "zombie"])
	_site("sunken_bell", "Sunken Bell", "ruins", Vector2i(180, 138), ["zombie", "skeleton"])
	_site("ferryman", "Ferryman’s Rest", "marsh", Vector2i(96, 137))
	_site("honey_fold", "Honey Fold", "farm", Vector2i(-91, 139), ["goblin", "wolf"])
	_site("ember_hold", "Ember Hold", "watch", Vector2i(-166, 141), ["wild_orc", "goblin"])
	_site("thorn_cut", "Thorn Cut", "logging", Vector2i(-185, 71), ["wolf", "wolf"])
	_site("hush_spring", "Hush Spring", "spring", Vector2i(-189, -63))

	# Follow gold flowers off the road. No dirt path gives the secret away.
	_secret("hazel", Vector2i(-68, 4), Vector2i(-61, 24))
	_secret("orchid", Vector2i(0, -54), Vector2i(21, -48), true)
	_secret("fox", Vector2i(-48, 83), Vector2i(-67, 102))
	_secret("mist", Vector2i(108, -22), Vector2i(87, -32), true)
	_secret("lily", Vector2i(105, 67), Vector2i(90, 51))
	_secret("thistle", Vector2i(-189, -63), Vector2i(-165, -49), true)
	_secret("frost", Vector2i(-86, -143), Vector2i(-59, -127))
	_secret("dawn", Vector2i(98, -137), Vector2i(124, -152), true)
	_secret("talon", Vector2i(186, -66), Vector2i(165, -42))
	_secret("hollow", Vector2i(186, 68), Vector2i(202, 95), true)
	_secret("heron", Vector2i(96, 137), Vector2i(122, 151))
	_secret("clover", Vector2i(-91, 139), Vector2i(-116, 153), true)
	for id: StringName in [&"iron_pass", &"last_light", &"sunken_bell", &"ember_hold"]:
		secrets[id] = {"cell": sites[id].center + Vector2i(2, 3), "mode": &"guard"}

func _secret(id: StringName, start: Vector2i, end: Vector2i, puzzle: bool = false) -> void:
	secrets[id] = {"cell": end, "mode": &"chime" if puzzle else &"trail"}
	var delta := Vector2(end - start)
	var steps := ceili(delta.length())
	for step: int in range(steps + 1):
		var t := float(step) / steps
		var bend := delta.normalized().orthogonal() * sin(t * TAU) * 2.5
		var spot := start + Vector2i((delta * t + bend).round())
		_take(_clearings, spot, 1)
		if step > 3 and step % 4 == 0:
			trail_marks.append(spot)
	_take(_clearings, end, 8)
	if id in [&"frost", &"talon"]:
		# Two walls with opposite openings wind around the prize.
		for x: int in range(-7, 8, 2):
			for side: int in [-1, 1]:
				props.append({"cell": end + Vector2i(x, side * 7), "name": "boulder",
					"mirrored": side > 0})
				if x * side < 4:
					props.append({"cell": end + Vector2i(x, side * 3),
						"name": "boulder_mossy", "mirrored": side > 0})
		for y: int in range(-5, 6, 2):
			for side: int in [-1, 1]:
				if y * side >= -1:
					props.append({"cell": end + Vector2i(side * 7, y), "name": "boulder",
						"mirrored": side > 0})
		return
	var marsh := is_swamp(end)
	for side: int in [-1, 1]:
		for row: int in [-1, 1]:
			var corner := end + Vector2i(side * 7, row * 5)
			var prop := "willow" if marsh else "tree_fruit"
			if puzzle:
				prop = "pillar" if row < 0 else "menhir"
			props.append({"cell": corner, "name": prop, "mirrored": side > 0})
	# A broken wreath of local plants surrounds the resting place.
	for i: int in 24:
		if i % 6 == 0:
			continue
		var petal := Vector2.from_angle(i * TAU / 24) * Vector2(6, 5)
		var plant := "cattail_b" if marsh else "mushroom"
		if puzzle:
			plant = "flower_white" if i % 2 == 0 else "flower_purple"
		cover.append({"cell": end + Vector2i(petal.round()), "name": plant, "mirrored": i > 12})

func _site(id: StringName, title: String, theme: StringName, center: Vector2i,
		pack: Array[StringName] = []) -> void:
	var site := Site.new(id, title, theme, center)
	sites[id] = site
	# Keep the apron grassy and free of random obstacles.
	for y: int in range(-7, 8):
		for x: int in range(-8, 9):
			_clearings[center + Vector2i(x, y)] = true
	_disc(center, 4 if theme in [&"den", &"marsh", &"spring"] else 5)
	if theme in [&"ruins", &"forge", &"shrine", &"watch"]:
		for y: int in range(-4, 5):
			for x: int in range(-4, 5):
				var tile := center + Vector2i(x, y)
				if x * x + y * y <= 10 + absi(hash(tile)) % 10:
					stone.append(tile)
	for index: int in pack.size():
		var offset := Vector2i(index * 3 - 3, 0) if pack.size() == 3 else Vector2i(index * 4 - 2, 0)
		if center not in CAMPS and center not in APPROACH_CAMPS:
			offset.y = -2 if index == 1 else 1
		var slot := StringName("guard_%d" % index)
		site.roster[slot] = pack[index]
		enemies.append({"cell": center + offset, "species": pack[index], "site_id": id, "slot": slot})

## The south-east wetland: a wavy western bank and a wavy northern edge.
static func is_swamp(cell: Vector2i) -> bool:
	var top: int = 32 + roundi(sin(cell.x * 0.11) * 3.0 + sin(cell.x * 0.29 + 1.3) * 1.5)
	return cell.y >= top and cell.x >= 76 + roundi(sin(cell.y * 0.045) * 4.0)

func is_water(cell: Vector2i) -> bool:
	return cell.x >= river_left_at(cell.y) and cell.x <= river_left_at(cell.y) + 8

static func river_left_at(row: int) -> int:
	return RIVER_LEFT + roundi(sin(row * 0.035) * 6.0)

func is_bridge(cell: Vector2i) -> bool:
	if not is_water(cell):
		return false
	# Only the deck between the parapets is open; the arches below stay water.
	for row: int in BRIDGES:
		if absi(cell.y - row) <= 1:
			return true
	return false

func is_reserved(cell: Vector2i, margin: int = 0) -> bool:
	if TOWN.grow(margin).has_point(cell) or Rect2i(33, -24, 25, 43).grow(margin).has_point(cell):
		return true
	if cell.x >= river_left_at(cell.y) - margin - 2 and cell.x <= river_left_at(cell.y) + 10 + margin:
		return true
	for y: int in range(-margin, margin + 1):
		for x: int in range(-margin, margin + 1):
			var spot := cell + Vector2i(x, y)
			if roads.has(spot) or _clearings.has(spot):
				return true
	return false

func _road(points: Array[Vector2i], radius: int, outside_town: bool = false) -> void:
	for index: int in range(points.size() - 1):
		var start: Vector2 = points[index]
		var end: Vector2 = points[index + 1]
		var steps: int = ceili(start.distance_to(end))
		var normal: Vector2 = (end - start).normalized().orthogonal()
		for step: int in range(steps + 1):
			var weight: float = float(step) / maxi(steps, 1)
			var point: Vector2 = start.lerp(end, weight)
			if not TOWN.grow(14).has_point(Vector2i(point)):
				var bank_distance: float = absf(point.x - 65.0)
				var town_distance: float = maxf(absf(point.x) - 46, absf(point.y) - 40)
				var bend: float = sin(weight * PI) * sin(weight * TAU) * minf(steps * 0.12, 9.0)
				var fade: float = smoothstep(14.0, 30.0, bank_distance)
				point += normal * bend * fade * smoothstep(0.0, 12.0, town_distance)
			if outside_town and TOWN.has_point(Vector2i(point.round())):
				continue
			_disc(Vector2i(point.round()), radius, true)

# Narrow the cart road where it winds between yards. Keep the gate approaches full width.
func _street(points: Array[Vector2i], radius: int) -> void:
	for index: int in range(points.size() - 1):
		var start: Vector2 = points[index]
		var end: Vector2 = points[index + 1]
		var steps: int = ceili(start.distance_to(end))
		for step: int in range(steps + 1):
			var center := Vector2i(start.lerp(end, float(step) / maxi(steps, 1)).round())
			var width: int = radius
			if radius == 2 and TOWN.grow(-6).has_point(center):
				if sin(center.x * 0.39 + center.y * 0.52) < -0.25:
					width = 1
			# Round corners on wide roads and fill diagonals on narrow lanes.
			for y: int in range(-width, width + 1):
				for x: int in range(-width, width + 1):
					if x * x + y * y <= width * width + 1:
						roads[center + Vector2i(x, y)] = true

# A tidy dooryard in front of a door, rather than a round clearing that hides the base.
func _dooryard(cell: Vector2i) -> void:
	for y: int in range(0, 4):
		var half: int = 2 if y < 2 else 1
		for x: int in range(-half, half + 1):
			roads[cell + Vector2i(x, y)] = true

func _disc(center: Vector2i, radius: int, path: bool = false) -> void:
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			if x * x + y * y <= radius * radius:
				roads[center + Vector2i(x, y)] = true
				if path:
					_paths[center + Vector2i(x, y)] = true

# Rocks, fallen wood, undergrowth and bank reeds. A separate generator keeps the
# seeded trees, details and enemies identical to earlier versions of the region.
func _scatter(value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([value, "scatter"])
	var taken: Dictionary[Vector2i, bool] = {}
	for item: Dictionary in cover:
		taken[item.cell] = true
	for tree: Dictionary in trees:
		for y: int in range(-1, 2):
			for x: int in range(-2, 3):
				taken[tree.cell + Vector2i(x, y)] = true
	for detail: Dictionary in details:
		taken[detail.cell] = true
	for y: int in range(BOUNDS.position.y + 3, BOUNDS.end.y - 3, 4):
		for x: int in range(BOUNDS.position.x + 3, BOUNDS.end.x - 3, 4):
			var cell := Vector2i(x + rng.randi_range(-1, 1), y + rng.randi_range(-1, 1))
			if is_reserved(cell, 1) or taken.has(cell):
				continue
			var wet: bool = is_swamp(cell)
			var roll: float = rng.randf()
			# Solid props keep clear of trunks and roads; plants may grow at their feet.
			if roll < 0.2 and not is_reserved(cell, 2) and not _near(taken, cell, 1):
				var names: Array[String] = DRY_PROPS
				if wet:
					names = WET_PROPS
				elif cell.y < -50:
					names = NORTH_PROPS
				elif cell.y > 55:
					names = SOUTH_PROPS
				props.append({"cell": cell, "name": names[rng.randi() % names.size()],
					"mirrored": rng.randf() < 0.5})
				_take(taken, cell, 2)
			elif roll < 0.75:
				_cover_cluster(rng, cell, wet, taken)
	# Waymarks lead into the outer loops. Fit each beside its junction after
	# scatter so a marker never displaces a tree or blocks the beaten path.
	for fork: Vector2i in [Vector2i(-135, 4), Vector2i(-82, 4), Vector2i(0, -96),
			Vector2i(40, -68), Vector2i(85, -68), Vector2i(134, 4),
			Vector2i(87, 76), Vector2i(44, 76), Vector2i(0, 102)]:
		for offset: Vector2i in [Vector2i(-4, -4), Vector2i(4, -4), Vector2i(-4, 4),
				Vector2i(4, 4), Vector2i(5, -3), Vector2i(-5, 3)]:
			var spot := fork + offset
			if is_reserved(spot, 1) or _near(taken, spot, 1):
				continue
			props.append({"cell": spot, "name": "signpost", "mirrored": offset.x < 0})
			break
	# Reeds line both river banks, leaving the bridge approaches clear.
	for row: int in range(BOUNDS.position.y, BOUNDS.end.y):
		var near_bridge: bool = false
		for bridge: int in BRIDGES:
			near_bridge = near_bridge or absi(row - bridge) <= 5
		if near_bridge:
			continue
		for x: int in [river_left_at(row) - 2, river_left_at(row) + 10]:
			if rng.randf() < 0.3:
				var names: Array[String] = ["reed", "reeds", "reeds", "weeds", "sprouts", "cattail"]
				cover.append({"cell": Vector2i(x, row), "name": names[rng.randi() % names.size()],
					"mirrored": rng.randf() < 0.5})

## Keep landmark footprints and a one-cell margin off trails.
func on_through_path(cell: Vector2i) -> bool:
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			if _paths.has(cell + Vector2i(x, y)):
				return true
	return false

func _cover_cluster(rng: RandomNumberGenerator, cell: Vector2i, wet: bool,
		taken: Dictionary[Vector2i, bool]) -> void:
	var names: Array[String]
	if wet:
		names = ["fern", "fern_b", "rush", "cattail", "mushroom", "pebble"]
	elif cell.y < -50:
		names = ["fern", "fern_b", "bush", "mushroom", "pebbles", "flower_white"]
	elif cell.y > 55:
		names = ["flowers", "flower_red", "flower_purple", "daisy", "sprouts", "weeds"]
	else:
		names = ["flowers", "flower_red", "flower_purple", "flower_white", "sprouts", "sprouts",
			"weeds", "bush", "bush_small", "fern", "mushroom", "daisy", "pebbles", "weeds"]
	var first: String = names[rng.randi() % names.size()]
	for index: int in range(rng.randi_range(1, 4)):
		var spot: Vector2i = cell + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-1, 1))
		if taken.has(spot) or is_reserved(spot, 1):
			continue
		# Clusters repeat their first plant so patches read as one kind of growth.
		var plant: String = first if rng.randf() < 0.6 else names[rng.randi() % names.size()]
		cover.append({"cell": spot, "name": plant, "mirrored": rng.randf() < 0.5})
		taken[spot] = true

func _near(taken: Dictionary[Vector2i, bool], cell: Vector2i, radius: int) -> bool:
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			if taken.has(cell + Vector2i(x, y)):
				return true
	return false

func _take(taken: Dictionary[Vector2i, bool], cell: Vector2i, radius: int) -> void:
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			taken[cell + Vector2i(x, y)] = true
