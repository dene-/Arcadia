@tool

class_name RegionLayout
extends RefCounted

## Fixed landmarks and surface queries for the painted region.
## Coordinates are 8-pixel terrain cells. Town and landmarks are authored and stable.
const Site = preload("res://game/world/region/wilderness_site.gd")
const BOUNDS := Rect2i(-216, -170, 432, 340)
const TOWN := Rect2i(-48, -36, 106, 88)
## Stable interior order. Exterior positions belong to building instances.
const HOMES: Array[Dictionary] = [
	{"job": "alchemist"},
	{"job": "jeweller"},
	{"job": "tailor"},
	{"job": "blacksmith"},
	{"job": "cooker"},
	{"job": "carpenter"},
	{"job": "dyer"},
	{"job": "butcher"},
	{"job": "furrier"},
	{"job": "voss_house"},
	{"job": "watch_house"},
	{"job": "rowan_farm"},
]
const PUBLIC_BUILDINGS: Array[Dictionary] = [
	{"id": "school", "label": "the schoolhouse"},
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
const ObjectScene = preload("res://game/world/region/map_object.gd")
const ActorPlacement = preload("res://game/world/region/actor_placement.gd")
const Windmill = preload("res://game/world/region/windmill.gd")

var objects: Array[ObjectScene] = []
var prop_layers: Array[TileMapLayer] = []
var actors: Array[ActorPlacement] = []
var entrances: Dictionary[String, Vector2] = {}
var stalls: Dictionary[int, Sprite2D] = {}
var treetops: Array[Vector2] = []
var bridges: Array[Rect2i] = []
var town: Dictionary[String, Vector2] = TOWN_PLACES.duplicate()
var mills: Array[AnimatedSprite2D] = []
var enemies: Array[Dictionary] = []
var secrets: Dictionary[StringName, Dictionary] = {}
var trail_marks: Array[Vector2i] = []
var sites: Dictionary[StringName, Site] = {}
var _paths: TileMapLayer
var _cobbles: TileMapLayer
var _river: TileMapLayer
var _wet_grass: TileMapLayer

## Index the authored placements once per load. Terrain queries read cells directly.
func bind(region: Node2D) -> void:
	_paths = region.get_node("Paths")
	_cobbles = region.get_node("Cobbles")
	_river = region.get_node("River")
	_wet_grass = region.get_node("WetGrass")

	town = TOWN_PLACES.duplicate()
	prop_layers.assign([region.get_node("Props"), region.get_node("OutdoorProps"),
		region.get_node("PottedPlants"), region.get_node("Outbuildings")])
	objects.clear()
	actors.clear()
	entrances.clear()
	stalls.clear()
	treetops.clear()
	var woodland: TileMapLayer = region.get_node("Woodland")
	for cell: Vector2i in woodland.get_used_cells():
		var tile := woodland.get_cell_tile_data(cell)
		if tile != null:
			var foot := woodland.map_to_local(cell) + Vector2(tile.get_custom_data("anchor"))
			treetops.append(region.to_local(woodland.to_global(foot)))
	bridges.clear()
	mills.clear()
	sites.clear()
	secrets.clear()
	enemies.clear()
	trail_marks.clear()
	for marker: Marker2D in region.get_node("Sites").get_children():
		var id: StringName = marker.get_meta("id")
		var cell := _cell(region, marker)
		sites[id] = Site.new(id, marker.get_meta("title"), marker.get_meta("theme"), cell)
	for marker: Marker2D in region.get_node("Treasures").get_children():
		var mode: StringName = marker.get_meta("mode")
		var cell := _cell(region, marker)
		secrets[marker.get_meta("id")] = {"cell": cell, "mode": mode}
		if marker.has_meta("trail_start"):
			_trail(marker.get_meta("trail_start"), cell)
	for marker: Marker2D in region.get_node("TownPlaces").get_children():
		town[marker.get_meta("id")] = region.to_local(marker.global_position)
	_collect(region, region)

func _cell(region: Node2D, node: Node2D) -> Vector2i:
	return Vector2i((region.to_local(node.global_position) / 8.0).round())

## Accept instances dragged into any organizational Node2D folder in the region.
func _collect(region: Node2D, folder: Node2D) -> void:
	for node: Node in folder.get_children():
		if node is ObjectScene:
			objects.append(node)
			var foot := region.to_local(node.global_position)
			if not node.building_id.is_empty():
				if entrances.has(node.building_id):
					push_warning("Repeated building ID %s. Only the first gets a door." % node.building_id)
				else:
					entrances[node.building_id] = foot
			if node.stall_index >= 0 and not stalls.has(node.stall_index):
				stalls[node.stall_index] = node
			if node.has_node("Parapet"):
				bridges.append(Rect2i(_cell(region, node) + Vector2i(2, 1), Vector2i(9, 3)))
		elif node is Windmill:
			mills.append(node)
		elif node is ActorPlacement:
			actors.append(node)
			if node.species != "resident":
				var species := StringName(node.species)
				enemies.append({"cell": _cell(region, node), "species": species,
					"site_id": node.site_id, "slot": node.slot})
				if sites.has(node.site_id) and not node.slot.is_empty():
					sites[node.site_id].roster[node.slot] = species
		elif node.get_class() == "Node2D":
			_collect(region, node)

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
	for deck: Rect2i in bridges:
		if deck.has_point(cell):
			return true
	return false

func _trail(start: Vector2i, end: Vector2i) -> void:
	var delta := Vector2(end - start)
	var steps := ceili(delta.length())
	for step: int in range(steps + 1):
		var t := float(step) / steps
		var bend := delta.normalized().orthogonal() * sin(t * TAU) * 2.5
		var spot := start + Vector2i((delta * t + bend).round())
		if step > 3 and step % 4 == 0:
			trail_marks.append(spot)
