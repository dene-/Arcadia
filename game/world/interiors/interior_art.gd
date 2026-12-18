class_name InteriorArt
extends Node2D

## Static room art shares the navigation plan's native pixel coordinates. Only furniture
## needs a separate sort origin, so the shell and all inlaid details draw as one item.
const ATLAS: Texture2D = preload("res://assets/art/tilesets/towns/homesteads.png")
const FLOOR_ROWS: Dictionary[String, int] = {
	"oak": 0, "parquet": 1, "cobble": 2, "earth": 3, "planks": 4, "boards": 5,
}
const DISPLAYS: Array[String] = [
	"herbs", "bottles", "bolts", "mugs", "silks", "hams", "pelts", "wheat",
]
const LAMP := Rect2i(152, 48, 8, 16)
const FURNITURE: Dictionary[String, Rect2i] = {
	"bookcase": Rect2i(0, 160, 16, 24), "bookcase_full": Rect2i(16, 160, 16, 24),
	"shelf_glass": Rect2i(128, 192, 16, 16), "cupboard": Rect2i(160, 192, 16, 16),
	"pantry": Rect2i(160, 192, 16, 16), "shelf_wares": Rect2i(144, 192, 16, 16),
	"board": Rect2i(80, 160, 24, 24), "hearth": Rect2i(104, 160, 24, 32),
	"oven": Rect2i(0, 208, 24, 32), "stove": Rect2i(24, 208, 24, 32),
	"chest": Rect2i(48, 208, 16, 16), "furnace": Rect2i(184, 208, 24, 32),
	"table_papers": Rect2i(32, 144, 16, 16), "counter_ledger": Rect2i(48, 144, 16, 16),
	"table_tools": Rect2i(64, 144, 16, 16), "table_cloth": Rect2i(80, 144, 16, 16),
	"table_work": Rect2i(96, 144, 16, 16), "counter": Rect2i(112, 144, 16, 16),
	"counter_kitchen": Rect2i(160, 144, 16, 16),
}
const WARES: Dictionary[String, Rect2i] = {
	"jeweller": Rect2i(16, 144, 16, 16), "butcher": Rect2i(128, 144, 16, 16),
	"furrier": Rect2i(144, 144, 16, 16),
}

var _shades: Dictionary[Vector2i, Texture2D] = {}
var _plan: Dictionary
var _bounds: Rect2i
var _art := RegionArt.new()

func build(room: Node2D, plan: Dictionary, job: String) -> InteriorLighting:
	_plan = plan
	_bounds = Rect2i(plan.floor.position * 8, plan.floor.size * 8)
	name = "InteriorArt"
	material = _art.detail
	z_index = -6
	room.add_child(self)
	var lighting := InteriorLighting.new()
	room.add_child(lighting)
	lighting.setup(plan)
	var counts: Dictionary[String, int] = {}
	for item: Dictionary in plan.props:
		var kind: String = item.kind
		var index: int = counts.get(kind, 0)
		counts[kind] = index + 1
		var sprite := _furnish(room, item, _region(job, kind, index))
		sprite.name = kind.to_pascal_case()
		if kind in ["stool", "seat", "stool_round", "footstool"]:
			sprite.z_index = -2
		# Mouths, grates and table edges use pixel offsets from the sprite's foot.
		match kind:
			"hearth", "furnace":
				var y: int = -11 if kind == "hearth" else -12
				lighting.fixture(sprite, Vector2i(0, y), InteriorLighting.Source.HEARTH)
			"stove":
				lighting.fixture(sprite, Vector2i(-3, -12), InteriorLighting.Source.GRATE)
			"oven":
				lighting.fixture(sprite, Vector2i(0, -17), InteriorLighting.Source.OVEN)
			"table", "table_papers", "counter_ledger", "table_cloth", "table_meal":
				if index == 0:
					lighting.fixture(sprite, Vector2i(-4, -15), InteriorLighting.Source.CANDLE)
	for group: String in plan.seats:
		for point: Vector2 in plan.seats[group]:
			_seat(room, point, group == "pupils")
	for side: int in [_bounds.position.x - 4, _bounds.end.x + 4]:
		var point := Vector2(side, 0)
		var lamp := _sprite(room, LAMP, point - Vector2(4, 8))
		lamp.z_index = -3
		lighting.fixture(lamp, Vector2i(4, 6), InteriorLighting.Source.LANTERN)
	return lighting

func _region(job: String, kind: String, index: int) -> Rect2i:
	if job == "watch_house" and kind == "table_tools":
		return FURNITURE.table_work
	match kind:
		"bed":
			var shade: int = 0 if _plan.rugs.is_empty() else _plan.rugs[0].color
			return Rect2i((index + shade) % 5 * 16, 128, 16, 16)
		"bench":
			return Rect2i(128 + index % 3 * 16, 160, 16, 16)
		"table":
			if job == "dyer":
				return Rect2i(176, 144, 16, 16)
			if index == 0:
				return Rect2i(0, 144, 16, 16)
			return Rect2i(64 + (index - 1) % 4 * 16, 208, 16, 16)
		"counter_cloth":
			return WARES.get(job, Rect2i())
	return FURNITURE.get(kind, Rect2i())

# Both art sets sort at the original foot and share the plan's collision dimensions.
func _furnish(room: Node2D, item: Dictionary, region: Rect2i) -> Sprite2D:
	var prop: Array = TownInteriorLayout.PROPS[item.kind]
	if not region.has_area():
		return _art.sprite(room, prop[0], prop[1], item.foot, prop[2])
	var sprite := _sprite(room, region, item.foot)
	sprite.offset = Vector2(-region.size.x * 0.5, -region.size.y)
	var size: Vector2 = prop[2].size
	if size != Vector2.ZERO:
		RegionArt.barrier(sprite, Vector2(0, -size.y * 0.5), size)
	return sprite

func _sprite(parent: Node2D, region: Rect2i, point: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = ATLAS
	sprite.material = _art.detail
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.position = point
	parent.add_child(sprite)
	return sprite

# People can approach a low stool from either side. Its top stays below the actor
# and contact shadow even when steering stops a pixel short of the target.
func _seat(room: Node2D, foot: Vector2, round_seat: bool) -> void:
	var region := Rect2i(240 if round_seat else 232, 208, 8, 8)
	var stool := _sprite(room, region, foot)
	stool.name = "Stool"
	stool.offset = Vector2(-4, -6)
	stool.z_index = -2

func _draw() -> void:
	for zone: Array in _plan.floors:
		var area: Rect2i = zone[0]
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				var tile: int = posmod(x + 3 * y, 8)
				_stamp(Rect2i(tile * 8, FLOOR_ROWS[zone[1]] * 8, 8, 8), Vector2i(x, y) * 8)
	# Trace the work area with offcuts, straw or scale where it was produced.
	for prop: Dictionary in _plan.props:
		if prop.kind in ["hay_bale", "sawhorse", "anvil", "furnace"]:
			var metal: bool = prop.kind in ["anvil", "furnace"]
			var debris := Rect2i(160 if metal else 152, 208, 8, 8)
			for offset: Vector2i in [Vector2i(-10, 1), Vector2i(1, 4), Vector2i(9, -3)]:
				var point := Vector2i(prop.foot) + offset
				if _bounds.encloses(Rect2i(point, debris.size)):
					_stamp(debris, point)
	for rug: Dictionary in _plan.rugs:
		var region: Rect2i = TownInteriorLayout.RUG_REGIONS[rug.color]
		if rug.style == "runner":
			region = Rect2i(rug.color * 48, 240, 48, 16)
		elif rug.style == "hide":
			region = Rect2i(160, 104, 32, 24)
		var origin := Vector2i(rug.foot) - Vector2i(region.size.x >> 1, region.size.y)
		_stamp(region, origin.clamp(_bounds.position, _bounds.end - region.size))
	for wall: Rect2 in TownInteriorLayout.partition_rects(_plan):
		_edge_shade(Rect2i(wall))
	for footprint: Rect2 in TownInteriorLayout.footprints(_plan):
		# Native-size contact patches keep their steps aligned at every integer zoom.
		var size := Vector2i(footprint.size) + Vector2i(8, 6)
		if not _shades.has(size):
			_shades[size] = RegionAtmosphere.pixel_falloff(size, 5)
		var origin := (footprint.get_center() - Vector2(size) * 0.5).round()
		draw_texture(_shades[size], origin, Color(0.13, 0.055, 0.11, 0.56))
	_walls()
	_partitions()

func _stamp(region: Rect2i, origin: Vector2i) -> void:
	draw_texture_rect_region(ATLAS, Rect2i(origin, region.size), region)

func _edge_shade(rect: Rect2i) -> void:
	for width: int in [5, 3, 1]:
		draw_rect(rect.grow(width).intersection(_bounds), Color(0.13, 0.04, 0.09, 0.12))

func _walls() -> void:
	var left: int = _bounds.position.x
	var right: int = _bounds.end.x
	var top: int = _bounds.position.y
	var bottom: int = _bounds.end.y
	var panel: int = 0 if _plan.wall == "plank" else 32
	for inset: int in [3, 2, 1]:
		draw_rect(_bounds.grow(-inset), Color(0.13, 0.04, 0.09, 0.16), false, inset * 2)
	# Keep all framing outside the floor. The stair fits between the corner posts
	# even for doors one cell from the edge of the room.
	for x: int in range(left, right, 32):
		var width: int = mini(32, right - x)
		_stamp(Rect2i(panel, 48, width, 24), Vector2i(x, top - 24))
		_stamp(Rect2i(80, 48, width, 16), Vector2i(x, bottom))
	for y: int in range(top - 24, bottom, 8):
		_stamp(Rect2i(64, 48, 8, 8), Vector2i(left - 8, y))
		_stamp(Rect2i(72, 48, 8, 8), Vector2i(right, y))
	for side: int in [left - 8, right]:
		var row: int = 48 if side < left else 64
		_stamp(Rect2i(112, row, 8, 16), Vector2i(side, top - 24))
		_stamp(Rect2i(120, row, 8, 16), Vector2i(side, bottom))
	_stamp(Rect2i(128, 48, 16, 24), Vector2i(_plan.door_x - 8, bottom))
	_stamp(Rect2i(184, 64, 16, 8), Vector2i(_plan.door_x - 8, bottom - 8))
	for window: Array in _plan.windows:
		_stamp(Rect2i(window[1] * 24, 80, 24, 24), Vector2i(window[0] - 12, top - 23))
	for picture: Dictionary in _plan.decor:
		var rack: int = DISPLAYS.find(picture.kind)
		if rack >= 0:
			_stamp(Rect2i(rack * 16, 192, 16, 16), Vector2i(picture.x - 8, top - 23))
		elif picture.kind == "wall_shield":
			_stamp(Rect2i(176, 192, 16, 16), Vector2i(picture.x - 8, top - 22))
		else:
			var prop: Array = TownInteriorLayout.PROPS[picture.kind]
			var size: Vector2i = prop[1].size
			var point := Vector2i(picture.x, top - 15) - Vector2i(size.x >> 1, size.y >> 1)
			var frame: int = 120 if size.x == 8 else 144
			if picture.kind in ["wall_swords", "wall_rack"]:
				_stamp(Rect2i(192, 192, 24, 16), Vector2i(picture.x - 12, top - 23))
			else:
				_stamp(Rect2i(frame, 80, 24, 16), Vector2i(picture.x - 12, top - 23))
			draw_texture_rect_region(_art.texture(prop[0]), Rect2i(point, size), prop[1])

func _partitions() -> void:
	for wall: Dictionary in _plan.partitions:
		var at: int = wall.at * 8
		for span: Vector2i in TownInteriorLayout.partition_spans(wall):
			if wall.axis == "h":
				for x: int in range(span.x, span.y, 3):
					var width: int = mini(3, span.y - x) * 8
					_stamp(Rect2i(128, 208, width, 16), Vector2i(x * 8, at))
			else:
				_upright(at, span)
		if wall.axis == "h" and wall.has("gap"):
			_stamp(Rect2i(184, 48, 16, 16), Vector2i(wall.gap * 8, at))

# The upright runs through the rail on the same centre line. Only free ends get caps.
func _upright(x: int, span: Vector2i) -> void:
	var top: int = span.x * 8
	var end: int = span.y * 8
	for y: int in range(top, end, 8):
		_stamp(Rect2i(160, 48, 8, 8), Vector2i(x, y))
	if top == _bounds.position.y:
		_stamp(Rect2i(216, 208, 8, 8), Vector2i(x, top - 6))
	else:
		_stamp(Rect2i(168, 48, 8, 8), Vector2i(x, top - 1))
	if end == _bounds.end.y:
		_stamp(Rect2i(208, 208, 8, 16), Vector2i(x, end))
		return
	for wall: Dictionary in _plan.partitions:
		if wall.axis == "h" and wall.at == span.y and wall["to"] * 8 == x:
			_stamp(Rect2i(224, 208, 8, 16), Vector2i(x, end))
			return
	_stamp(Rect2i(168, 48, 8, 8), Vector2i(x, end - 7))
