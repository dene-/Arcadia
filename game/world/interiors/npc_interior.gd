class_name NpcInterior
extends Node2D

## One furnished room with its own local navigation domain, kept alive while offscreen. A home
## lists its residents; a public room (the schoolhouse) has none and offers named seats instead.
var lighting: InteriorLighting
var layout: Dictionary
var floor_area: Rect2i
var bed_center: Vector2
var player_entrance: Vector2
## The household founder (or a home's own id); a public room's building id.
var resident_id: String
## Household order: the founder, then elders first. Empty for public rooms.
var residents: Array[String] = []
var resident_name: String
var job: String
var seed_value: int
var outside: Vector2
## The world space id of this room (`home:<founder>` or a public building id).
var space: StringName
## Where actors inside are, for dialogue context, and the exit door prompt.
var space_label: String
var exit_label: String = "Leave house"
var navigation := TownNavigation.new()
var door: BuildingDoor
var bed_spot: Vector2
var work_spot: Vector2
var meal_spot: Vector2
var entrance: Vector2

func _ready() -> void:
	layout = TownInteriorLayout.create(job, seed_value, resident_id, residents)
	floor_area = layout.floor
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var backdrop := Polygon2D.new()
	backdrop.polygon = PackedVector2Array([Vector2(-256, -200), Vector2(256, -200),
		Vector2(256, 200), Vector2(-256, 200)])
	backdrop.color = Color(0.045, 0.035, 0.03)
	backdrop.z_index = -20
	backdrop.light_mask = 0
	add_child(backdrop)
	lighting = InteriorArt.new().build(self, layout, job)
	var bounds := Rect2(Vector2(floor_area.position) * 8, Vector2(floor_area.size) * 8)
	RegionArt.barrier(self, Vector2(bounds.get_center().x, bounds.position.y - 8), Vector2(bounds.size.x + 16, 16))
	RegionArt.barrier(self, Vector2(bounds.position.x - 4, bounds.get_center().y), Vector2(8, bounds.size.y + 32))
	RegionArt.barrier(self, Vector2(bounds.end.x + 4, bounds.get_center().y), Vector2(8, bounds.size.y + 32))
	RegionArt.barrier(self, Vector2(bounds.get_center().x, bounds.end.y + 8), Vector2(bounds.size.x + 16, 16))
	for wall: Rect2 in TownInteriorLayout.partition_rects(layout):
		RegionArt.barrier(self, wall.get_center(), wall.size).name = "Partition"
	entrance = global_position + Vector2(layout.door_x, bounds.end.y - 8)
	player_entrance = global_position + Vector2(layout.door_x, bounds.end.y - 5)
	work_spot = global_position + Vector2(layout.work)
	meal_spot = global_position + Vector2(layout.meal)
	var bed: Vector2 = layout.get("bed", layout.work)
	bed_spot = global_position + bed + Vector2(0, 8)
	bed_center = global_position + bed + Vector2(-1, -6)
	navigation.area = Rect2i(Vector2i(global_position / 8) + floor_area.position - Vector2i(1, 2),
		floor_area.size + Vector2i(2, 4))
	door = BuildingDoor.new()
	door.name = "Exit"
	door.label = exit_label
	door.position = Vector2(layout.door_x, bounds.end.y - 2)
	door.facing = -1
	add_child(door)

## A resident's own bed: the standing spot beside it, or its mattress centre.
func bed_for(id: String, center: bool = false) -> Vector2:
	var foot: Vector2 = layout.beds.get(id, layout.get("bed", layout.work))
	return global_position + foot + (Vector2(-1, -6) if center else Vector2(0, 8))

## Each housemate has an authored place at the table, a full personal space from the others.
func meal_for(id: String) -> Vector2:
	return global_position + Vector2(layout.meals.get(id, layout.meal))

## Where a household member works indoors: the founder at the trade, others at their own corner.
func work_for(id: String) -> Vector2:
	return global_position + Vector2(layout.works.get(id, layout.work))

## A public room's named places to sit or stand (school desks, tavern stools).
func seats(group: String) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for seat: Vector2 in layout.seats.get(group, []):
		result.append(global_position + seat)
	return result

## A named standing spot (the teacher's place, the tavern floor); the work spot otherwise.
func spot(spot_name: String) -> Vector2:
	return global_position + Vector2(layout.spots.get(spot_name, layout.work))
