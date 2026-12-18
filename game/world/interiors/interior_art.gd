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
const STUCCO := "Minifantasy_TownsIIStuccoBuildingIndoorTileset.png"
const PLANK := "Minifantasy_TownsIIWoodenPlankBuildingIndoorTileset.png"
const PLASTER := Color("f6dcb4")
const WAINSCOT := Color("bd896b")
const GLOW := Rect2i(64, 0, 48, 48)
const SHADE := Rect2i(0, 48, 32, 16)
const LAMP := Rect2i(32, 48, 8, 16)
const BOOK := Rect2i(56, 48, 8, 8)
const LOAF := Rect2i(64, 48, 8, 8)
const DISH := Rect2i(72, 48, 8, 8)
const EMBERS := Rect2i(80, 48, 8, 8)
const JEWELS := Rect2i(88, 48, 8, 8)
const SLATE := Rect2i(96, 48, 8, 8)

var _plan: Dictionary
var _bounds: Rect2i
var _art := RegionArt.new()

func build(room: Node2D, plan: Dictionary, job: String) -> void:
	_plan = plan
	_bounds = Rect2i(plan.floor.position * 8, plan.floor.size * 8)
	name = "InteriorArt"
	z_index = -6
	room.add_child(self)
	var setting: int = 0
	for item: Dictionary in plan.props:
		var kind: String = item.kind
		var foot: Vector2 = item.foot
		var prop: Array = TownInteriorLayout.PROPS[kind]
		var sprite := _art.sprite(room, prop[0], prop[1], foot, prop[2])
		sprite.name = kind.to_pascal_case()
		match kind:
			"stool", "seat", "stool_round", "footstool":
				sprite.z_index = -2
			"oven", "hearth", "furnace":
				_sprite(sprite, EMBERS, Vector2(-4, -10))
				_light(room, foot - Vector2(0, 6))
			"stove":
				_light(room, foot - Vector2(0, 5))
			"table":
				_sprite(sprite, LOAF if setting % 2 == 0 else DISH, Vector2(-4, -12))
				setting += 1
			"counter_cloth":
				if job == "jeweller":
					_sprite(sprite, JEWELS, Vector2(-3, -10))
			"bench":
				_sprite(sprite, BOOK if setting % 3 != 1 else SLATE, Vector2(-4, -10))
				setting += 1
			"board":
				_sprite(sprite, SLATE, Vector2(-4, -11))
	for group: String in plan.seats:
		for point: Vector2 in plan.seats[group]:
			_seat(room, point, group == "pupils")
	for side: int in [_bounds.position.x - 2, _bounds.end.x + 2]:
		var point := Vector2(side, _lamp_height(side))
		var lamp := _sprite(room, LAMP, point - Vector2(4, 8))
		lamp.z_index = -3
		_light(room, point)

# Prefer a clear stretch of wall over hiding the lamp behind a shelf or headboard.
func _lamp_height(side: int) -> int:
	for y: int in [0, -12, 12, -24, 24]:
		if y - 8 < _bounds.position.y or y + 8 > _bounds.end.y:
			continue
		var clear: bool = true
		for item: Dictionary in _plan.props:
			if absf(item.foot.x - side) <= 10 and item.foot.y >= y - 6 and item.foot.y <= y + 20:
				clear = false
				break
		if clear:
			return y
	return 0

func _sprite(parent: Node2D, region: Rect2i, point: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = ATLAS
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.position = point
	parent.add_child(sprite)
	return sprite

# People can approach a low stool from either side. Its top stays below the actor
# and contact shadow even when steering stops a pixel short of the target.
func _seat(room: Node2D, foot: Vector2, round_seat: bool) -> void:
	var prop: Array = TownInteriorLayout.PROPS["stool_round" if round_seat else "stool"]
	var stool := _art.sprite(room, prop[0], prop[1], foot)
	stool.name = "Stool"
	stool.offset.y += 1
	stool.z_index = -2

func _light(room: Node2D, point: Vector2) -> void:
	var glow := _sprite(room, GLOW, point - Vector2(24, 24))
	glow.name = "Lamplight"
	glow.z_index = 1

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
			var debris := Rect2i(48 if metal else 40, 48, 8, 8)
			for offset: Vector2i in [Vector2i(-10, 1), Vector2i(1, 4), Vector2i(9, -3)]:
				var point := Vector2i(prop.foot) + offset
				if _bounds.encloses(Rect2i(point, debris.size)):
					_stamp(debris, point)
	for rug: Dictionary in _plan.rugs:
		var region: Rect2i = TownInteriorLayout.RUG_REGIONS[rug.color]
		if rug.runner:
			region = Rect2i(rug.color % 3 * 40, 104 + (16 if rug.color >= 3 else 0), 40, 16)
		var origin := Vector2i(rug.foot) - Vector2i(region.size.x >> 1, region.size.y)
		_stamp(region, origin.clamp(_bounds.position, _bounds.end - region.size))
	for wall: Rect2 in TownInteriorLayout.partition_rects(_plan):
		_edge_shade(Rect2i(wall))
	for footprint: Rect2 in TownInteriorLayout.footprints(_plan):
		var size := footprint.size + Vector2(8, 6)
		var origin := (footprint.get_center() - size * 0.5).round()
		draw_texture_rect_region(ATLAS, Rect2(origin, size), SHADE)
	_walls()
	_partitions()

func _stamp(region: Rect2i, origin: Vector2i) -> void:
	draw_texture_rect_region(ATLAS, Rect2i(origin, region.size), region)

func _edge_shade(rect: Rect2i) -> void:
	for width: int in [5, 3, 1]:
		draw_rect(rect.grow(width).intersection(_bounds), Color(0.13, 0.04, 0.09, 0.12))

# Use the pack's corner, skirting, door and window cuts at native scale. Both
# wall finishes share a frame. Only the infill and the thin partitions change.
func _walls() -> void:
	var left: int = _bounds.position.x
	var right: int = _bounds.end.x
	var top: int = _bounds.position.y
	var bottom: int = _bounds.end.y
	var frame: Texture2D = _art.texture(STUCCO)
	var timber: bool = _plan.wall == "plank"
	var tint := WAINSCOT if timber else PLASTER
	for inset: int in [3, 2, 1]:
		draw_rect(_bounds.grow(-inset), Color(0.13, 0.04, 0.09, 0.16), false, inset * 2)
	# Keep the frame outside the navigable floor, including where furniture sits flush
	# against a wall. The two 3 px corner strips line up with the pack's side rails.
	for x: int in range(left, right, 8):
		_panel(frame, x, top, Rect2i(40, 8, 8, 16), tint)
	for side: int in [left - 3, right]:
		var column: int = 32 if side < left else 53
		_panel(frame, side, top, Rect2i(column, 8, 3, 16), tint)
		for y: int in range(top, bottom, 8):
			draw_texture_rect_region(frame, Rect2i(side, y, 3, 8), Rect2i(column, 24, 3, 8), tint)
		draw_texture_rect_region(frame, Rect2i(side, bottom, 3, 16), Rect2i(column, 32, 3, 16), tint)
	for x: int in range(left, right, 8):
		draw_texture_rect_region(frame, Rect2i(x, bottom, 8, 16), Rect2i(40, 32, 8, 16), tint)
		if timber:
			for y: int in [top - 21, top - 14]:
				draw_texture_rect_region(_art.texture(PLANK), Rect2i(x, y, 8, 7),
					Rect2i(32, 15, 8, 7), Color(1.7, 1.55, 1.4))
	# Keep the pack's side corners intact even when the door is just one cell in.
	draw_texture_rect_region(frame, Rect2i(_plan.door_x - 6, bottom + 3, 12, 13),
		Rect2i(22, 163, 12, 13))
	for window: Array in _plan.windows:
		draw_texture_rect_region(frame, Rect2i(window[0] - 4, top - 20, 8, 9), Rect2i(24, 139, 8, 9))
		_stamp(Rect2i(window[1] * 16, 136, 16, 16), Vector2i(window[0] - 8, top - 23))
	for picture: Dictionary in _plan.decor:
		var rack: int = DISPLAYS.find(picture.kind)
		if rack >= 0:
			_stamp(Rect2i(rack * 16, 64, 16, 16), Vector2i(picture.x - 8, top - 23))
		else:
			var prop: Array = TownInteriorLayout.PROPS[picture.kind]
			var size: Vector2i = prop[1].size
			var point := Vector2i(picture.x, top - 15) - size / 2
			draw_texture_rect_region(_art.texture(prop[0]), Rect2i(point, size), prop[1])

# Repeat the plain centre band to fit the taller back wall without stretching pixels.
func _panel(frame: Texture2D, x: int, top: int, region: Rect2i, tint: Color) -> void:
	var width: int = region.size.x
	draw_texture_rect_region(frame, Rect2i(x, top - 24, width, 16), region, tint)
	for y: int in [top - 16, top - 12]:
		draw_texture_rect_region(frame, Rect2i(x, y, width, 4), Rect2i(region.position.x, 12, width, 4), tint)
	draw_texture_rect_region(frame, Rect2i(x, top - 8, width, 8), Rect2i(region.position.x, 16, width, 8), tint)

func _partitions() -> void:
	var frame: Texture2D = _art.texture(STUCCO)
	var timber: bool = _plan.wall == "plank"
	var tint := WAINSCOT if timber else PLASTER
	for wall: Dictionary in _plan.partitions:
		var at: int = wall.at * 8
		for span: Vector2i in TownInteriorLayout.partition_spans(wall):
			if wall.axis == "h":
				for x: int in range(span.x, span.y):
					draw_texture_rect_region(frame, Rect2i(x * 8, at, 8, 16), Rect2i(40, 8, 8, 16), tint)
			else:
				_upright(at, span, timber)
		if wall.axis == "h" and wall.has("gap"):
			draw_texture_rect_region(frame, Rect2i(wall.gap * 8 - 8, at, 32, 16),
				Rect2i(32, 88, 32, 16), tint)

func _upright(x: int, span: Vector2i, timber: bool) -> void:
	var texture: Texture2D = _art.texture(PLANK if timber else STUCCO)
	var tile := Rect2i(64 if timber else 80, 48, 8, 8)
	var tint := Color.WHITE if timber else PLASTER
	var top: int = span.x * 8
	var end: int = span.y * 8
	# Continue seamlessly into the horizontal rail, capping only exposed ends.
	if top == _bounds.position.y:
		draw_texture_rect_region(texture, Rect2i(x, top - 6, 8, 6), Rect2i(tile.position, Vector2i(8, 6)), tint)
	for y: int in range(top, end, 8):
		draw_texture_rect_region(texture, Rect2i(x, y, 8, 8), tile, tint)
	if end == _bounds.end.y:
		draw_texture_rect_region(texture, Rect2i(x, end, 8, 3), Rect2i(tile.position, Vector2i(8, 3)), tint)
		return
	for wall: Dictionary in _plan.partitions:
		if wall.axis == "h" and wall.at == span.y and wall["to"] * 8 == x:
			draw_texture_rect_region(_art.texture(STUCCO), Rect2i(x, end, 5, 16),
				Rect2i(51, 8, 5, 16), WAINSCOT)
			return
	# Use the short end face. A full two-cell face reads as a break in a thin wall.
	var cap := Rect2i(tile.position.x, 59 if timber else 67, 8, 5)
	draw_texture_rect_region(texture, Rect2i(x, end - 5, 8, 5), cap, tint)
