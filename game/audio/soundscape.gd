class_name Soundscape
extends RefCounted

## Map sound to the same eight-pixel cells used by terrain and room rendering.
const MILL := Vector2(424, -48)
var layout: RegionLayout
var buildings: TownBuildings
var sky: Dictionary = {"season": "spring", "night": false, "weather": "clear"}
var trading := false
var crowd := 0

func mill_position() -> Vector2:
	if layout != null and not layout.mills.is_empty():
		return layout.mills[0].global_position
	return MILL

func _market() -> Vector2:
	return layout.town.market if layout != null else RegionLayout.TOWN_PLACES.market

func room_for(space: StringName) -> NpcInterior:
	if buildings == null:
		return null
	return buildings.rooms.get(space)

func surface(point: Vector2, space: StringName) -> String:
	var room := room_for(space)
	if room != null:
		var local := Vector2i((room.to_local(point) / 8).floor())
		var material := "wood"
		for zone: Array in room.layout.floors:
			if zone[0].has_point(local):
				material = {"earth": "soil", "parquet": "parquet", "cobble": "stone"}.get(zone[1], "wood")
		return material
	var cell := Vector2i((point / 8).floor())
	if layout.is_bridge(cell):
		return "bridge"
	if layout.is_stone(cell):
		return "stone"
	if sky.weather in ["snow", "blizzard"]:
		return "snow"
	if layout.is_swamp(cell) and not layout.is_road(cell):
		return "swamp"
	if sky.weather in ["rain", "downpour"]:
		return "mud"
	if layout.is_soil(cell):
		return "soil"
	if layout.is_road(cell):
		return "dirt"
	return "leaves" if sky.season == "autumn" else "grass"

func _river_distance(cell: Vector2i) -> int:
	return layout.water_distance(cell, 17) if layout != null else 17

func theme(point: Vector2, space: StringName) -> String:
	var room := room_for(space)
	if room != null:
		return "tavern" if room.job == "cooker" else "hearth"
	var cell := Vector2i((point / 8).floor())
	if RegionTown.CEMETERY.has_point(cell):
		return "cemetery"
	if _river_distance(cell) <= 5:
		return "river"
	if layout != null and layout.is_swamp(cell):
		return "mire"
	if RegionTown.FIELD.has_point(cell) or RegionLayout.TOWN.grow(10).has_point(cell) \
			and not RegionLayout.TOWN.has_point(cell):
		return sky.season
	if RegionLayout.TOWN.has_point(cell):
		if trading and point.distance_to(_market()) < 70:
			return "market"
		return "lanterns" if sky.night else "rekala"
	if layout != null:
		for id: StringName in layout.sites:
			var site := layout.sites[id]
			if cell.distance_squared_to(site.center) <= 64:
				if site.theme == &"barrow":
					return "cemetery"
				if site.theme in [&"ruins", &"shrine", &"forge", &"watch"]:
					return "stones"
	return "canopy" if sky.night else "woods"

func ambience(point: Vector2, space: StringName) -> Dictionary:
	var layers := {}
	var room := room_for(space)
	if room != null:
		layers.room = -31
		if room.job != "school":
			layers.fire = -27
		if sky.weather in ["rain", "downpour"]:
			layers.roof = -24 if sky.weather == "rain" else -18
		elif sky.weather == "blizzard":
			layers.gust = -30
		if crowd >= 3 and room.job in ["school", "cooker"]:
			layers.crowd = -29
		return layers

	var cell := Vector2i((point / 8).floor())
	var bank := _river_distance(cell)
	if bank < 17:
		layers.water = -17 - bank * 1.4
	var mill := point.distance_to(mill_position())
	if mill < 140:
		layers.mill = -19 - mill * 0.15
	if layout != null and layout.is_swamp(cell):
		layers.bog = -23
	elif not RegionLayout.TOWN.has_point(cell):
		layers.forest = -26 if sky.season != "autumn" else -21
	if crowd >= 4 and trading and point.distance_to(_market()) < 100:
		layers.crowd = -28
	layers.wind = -27
	match sky.weather:
		"blizzard": layers.gust = -16
		"downpour": layers.pour = -16
		"rain": layers.rain = -20
		"fog": layers.wind = -34
		"overcast": layers.wind = -22
		"snow": layers.wind = -32
		"heatwave": layers.bees = -25
		_:
			if sky.season != "winter":
				if sky.night:
					layers.crickets = -31
				else:
					layers.birds = -32 if sky.season == "spring" else -35
					if sky.season == "summer":
						layers.bees = -34
	return layers
