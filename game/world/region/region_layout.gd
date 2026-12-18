@tool

class_name RegionLayout
extends RefCounted

## Fixed landmarks and surface queries for the painted region.
## Coordinates are 8-pixel terrain cells. Town and landmarks are authored and stable.
const Site = preload("res://game/world/region/wilderness_site.gd")
const BOUNDS := Rect2i(-216, -170, 432, 340)
const TOWN := Rect2i(-48, -36, 106, 88)
const PLAYER_SPAWN := Vector2(-112, 24)
## Deck row to western bank column.
const BRIDGES: Dictionary[int, int] = {-68: 57, 4: 62, 76: 64, -137: 67, 137: 55}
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
const SCENERY = preload("res://game/resources/world/rekala_scenery.tres")

var enemies: Array[Dictionary] = []
var secrets: Dictionary[StringName, Dictionary] = {}
var trail_marks: Array[Vector2i] = []
var sites: Dictionary[StringName, Site] = {}
var _paths: TileMapLayer
var _cobbles: TileMapLayer
var _river: TileMapLayer
var _wet_grass: TileMapLayer

func _init() -> void:
	_wilderness()

## Read only the authored layers. Editing terrain must never replace a scene node.
func bind(region: Node2D) -> void:
	_paths = region.get_node("Paths")
	_cobbles = region.get_node("Cobbles")
	_river = region.get_node("River")
	_wet_grass = region.get_node("WetGrass")

func is_stone(cell: Vector2i) -> bool:
	return _cobbles != null and _cobbles.get_cell_source_id(cell) >= 0

func is_road(cell: Vector2i) -> bool:
	return _paths != null and _paths.get_cell_source_id(cell) >= 0 \
		and _paths.get_cell_atlas_coords(cell).y < 5 and not is_stone(cell)

func is_soil(cell: Vector2i) -> bool:
	return _paths != null and _paths.get_cell_atlas_coords(cell).y >= 10

func river_left_at(row: int) -> int:
	for x: int in range(BOUNDS.position.x, BOUNDS.end.x):
		if is_water(Vector2i(x, row)):
			return x
	return BOUNDS.end.x

## Limit ambience queries to the visible or audible range.
func water_distance(cell: Vector2i, limit: int) -> int:
	for distance: int in range(limit):
		var offset := Vector2i(distance, 0)
		if is_water(cell - offset) or is_water(cell + offset):
			return distance
	return limit

func is_swamp(cell: Vector2i) -> bool:
	return _wet_grass != null and _wet_grass.get_cell_source_id(cell) >= 0

func is_water(cell: Vector2i) -> bool:
	return _river != null and _river.get_cell_source_id(cell) >= 0

func is_bridge(cell: Vector2i) -> bool:
	for row: int in BRIDGES:
		if absi(cell.y - row) <= 1 and cell.x >= BRIDGES[row] and cell.x < BRIDGES[row] + 9:
			return true
	return false

func _wilderness() -> void:
	_site("cinder_keep", "Cinder Keep", "forge", Vector2i(-105, -75), ["goblin", "goblin", "base_orc"])
	_site("split_oak", "Split Oak", "logging", Vector2i(-73, -55), ["wild_orc", "wild_orc", "goblin"])
	_site("west_fold", "West Fold", "farm", Vector2i(-88, 52), ["wild_orc", "base_orc", "goblin"])
	_site("broken_arch", "Broken Arch", "ruins", Vector2i(-48, 83), ["base_orc", "base_orc", "wild_orc"])
	_site("sun_stones", "Sun Stones", "shrine", Vector2i(12, -82), ["wild_orc", "wild_orc", "base_orc"])
	_site("east_watch", "East Watch", "watch", Vector2i(88, -63), ["wild_orc", "wild_orc", "goblin"])
	_site("red_hollow", "Red Hollow", "den", Vector2i(121, -10), ["wild_orc", "wild_orc", "goblin"])
	_site("fen_hideout", "Fen Hideout", "marsh", Vector2i(105, 67), ["goblin", "wild_orc", "base_orc"])
	_site("ash_pit", "Ash Pit", "forge", Vector2i(29, 94), ["goblin", "wild_orc", "base_orc"])
	var scouts: Array[StringName] = [&"goblin", &"base_orc"]
	_site("west_toll", "West Toll", "watch", Vector2i(-68, -4), scouts)
	_site("north_works", "North Works", "logging", Vector2i(-6, -57), scouts)
	_site("east_toll", "East Toll", "watch", Vector2i(85, 13), scouts)
	_site("south_fold", "South Fold", "farm", Vector2i(-4, 70), scouts)
	_site("wolf_crag", "Wolf Crag", "den", Vector2i(-133, -103), ["wolf", "warg", "wolf"])
	_site("lost_choir", "Lost Choir", "ruins", Vector2i(-63, -99), ["bat", "skeleton", "bat"])
	_site("high_spring", "High Spring", "spring", Vector2i(41, -102))
	_site("howling_bend", "Howling Bend", "den", Vector2i(-149, -18), ["wolf", "wolf"])
	_site("sawyers_rest", "Sawyer’s Rest", "logging", Vector2i(-86, -21), ["bat", "bat"])
	_site("empty_byre", "Empty Byre", "farm", Vector2i(-135, 49), ["zombie", "wolf"])
	_site("low_barrow", "Low Barrow", "barrow", Vector2i(-125, 75),
		["skeleton", "zombie", "skeleton"])
	_site("hare_well", "Hare Well", "spring", Vector2i(-13, 105))
	_site("last_post", "Last Post", "watch", Vector2i(47, 92), ["skeleton", "skeleton"])
	_site("moon_ring", "Moon Ring", "shrine", Vector2i(91, -99), ["bat", "warg", "bat"])
	_site("dire_fell", "Dire Fell", "den", Vector2i(146, -81), ["wolf", "warg", "warg"])
	_site("rush_graves", "Rush Graves", "barrow", Vector2i(128, 37), ["zombie", "bat", "zombie"])
	_site("mire_end", "Mire End", "marsh", Vector2i(133, 87), ["zombie", "warg", "zombie"])
	_site("reed_bank", "Reed Bank", "marsh", Vector2i(87, 88), ["bat", "zombie"])

	_frontier()

func _frontier() -> void:
	_site("iron_pass", "Iron Pass", "forge", Vector2i(-173, -113), ["wild_orc", "base_orc"])
	_site("white_stairs", "White Stairs", "ruins", Vector2i(-86, -143), ["bat", "skeleton"])
	_site("ice_watch", "Ice Watch", "watch", Vector2i(15, -148), ["skeleton", "skeleton"])
	_site("owl_court", "Owl Court", "shrine", Vector2i(98, -137))
	_site("last_light", "Last Light", "barrow", Vector2i(171, -149), ["skeleton", "zombie"])
	_site("high_fang", "High Fang", "den", Vector2i(186, -66), ["warg", "wolf"])
	_site("reed_gate", "Reed Gate", "marsh", Vector2i(186, 68), ["bat", "zombie"])
	_site("sunken_bell", "Sunken Bell", "ruins", Vector2i(175, 143), ["zombie", "skeleton"])
	_site("ferryman", "Ferryman’s Rest", "marsh", Vector2i(96, 137))
	_site("honey_fold", "Honey Fold", "farm", Vector2i(-91, 139), ["goblin", "wolf"])
	_site("ember_hold", "Ember Hold", "watch", Vector2i(-190, 117), ["wild_orc", "goblin"])
	_site("thorn_cut", "Thorn Cut", "logging", Vector2i(-185, 71), ["wolf", "wolf"])
	_site("hush_spring", "Hush Spring", "spring", Vector2i(-189, -63))

	# Follow gold flowers off the road. No dirt path gives the secret away.
	_secret("hazel", Vector2i(-68, -4), Vector2i(-61, 24))
	_secret("orchid", Vector2i(-6, -57), Vector2i(21, -48), true)
	_secret("fox", Vector2i(-48, 83), Vector2i(-71, 94))
	_secret("mist", Vector2i(112, -13), Vector2i(87, -32), true)
	_secret("lily", Vector2i(105, 67), Vector2i(90, 51))
	_secret("thistle", Vector2i(-189, -63), Vector2i(-165, -49), true)
	_secret("frost", Vector2i(-86, -143), Vector2i(-59, -127))
	_secret("dawn", Vector2i(98, -137), Vector2i(124, -152), true)
	_secret("talon", Vector2i(186, -66), Vector2i(167, -29))
	_secret("hollow", Vector2i(186, 68), Vector2i(202, 95), true)
	_secret("heron", Vector2i(96, 137), Vector2i(124, 151))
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
		if step > 3 and step % 4 == 0:
			trail_marks.append(spot)

func _site(id: StringName, title: String, theme: StringName, center: Vector2i,
		pack: Array[StringName] = []) -> void:
	var site := Site.new(id, title, theme, center)
	sites[id] = site
	var formation: Array[Vector2i] = [Vector2i(-3, 1), Vector2i(2, -2), Vector2i(3, 2)]
	if theme in [&"den", &"marsh", &"barrow"]:
		formation = [Vector2i(-2, -2), Vector2i(3, 1), Vector2i(-2, 3)]
	elif theme in [&"watch", &"forge"]:
		formation = [Vector2i(-3, 0), Vector2i(2, 1), Vector2i(0, -2)]
	for index: int in pack.size():
		var offset := formation[index]
		if center.y < 0:
			offset.y *= -1
		var slot := StringName("guard_%d" % index)
		site.roster[slot] = pack[index]
		enemies.append({"cell": center + offset, "species": pack[index], "site_id": id, "slot": slot})
