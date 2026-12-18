@tool
extends Node2D

## The striped canvas and planks come from the village sheet. Leave an open serving
## window for the actual resident, with goods on either side of the counter.
const INK := Color("381e1a")
const WOOD := Color("a65426")
const GOODS: Dictionary = {
	"radishes": ["da3847", "ffd6ae"], "berries": ["743881", "ec5783"],
	"apples": ["cb3120", "ffd553"], "turnips": ["e5c688", "fff5c3"],
	"river trout": ["397d85", "afe7db"], "perch": ["768f3c", "ffcf66"],
	"smoked trout": ["b35324", "ffa767"], "salt fish": ["8786a0", "e6f4f4"],
	"oat rolls": ["b55c27", "ffcb76"], "honey cakes": ["c97912", "fff09d"],
	"rye loaves": ["8e4422", "d78949"], "flatbread": ["d49049", "ffdfa4"],
}
var _index: int
var _product: String = ""
var _staffed: bool = false
var _available: bool = false
var _elapsed: float = 0.0

func setup(stall: Sprite2D, index: int, atlas: Image) -> void:
	name = "Display"
	_index = index
	var frame := Image.create_empty(32, 38, false, Image.FORMAT_RGBA8)
	var left: int = index * 32
	frame.blit_rect(atlas, Rect2i(left, 216, 32, 12), Vector2i.ZERO)
	frame.blit_rect(atlas, Rect2i(left, 236, 32, 12), Vector2i(0, 26))
	for x: int in [3, 26]:
		frame.fill_rect(Rect2i(x, 12, 3, 14), INK)
		frame.fill_rect(Rect2i(x, 12, 1, 14), WOOD)
	stall.texture = ImageTexture.create_from_image(frame)
	stall.region_rect = Rect2(0, 0, 32, 38)
	stall.offset.y = -38
	stall.add_child(self)
	set_process(false)

func stock(product: String, staffed: bool, available: bool) -> void:
	if _product == product and _staffed == staffed and _available == available:
		return
	_product = product
	_staffed = staffed
	_available = available
	queue_redraw()

func exchange() -> void:
	_elapsed = 0.0
	set_process(true)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 1.4:
		set_process(false)
	queue_redraw()

func _draw() -> void:
	if not _staffed:
		for y: int in range(-26, -12, 3):
			draw_rect(Rect2(-10, y, 20, 3), INK)
			draw_rect(Rect2(-10, y, 20, 2), Color("794022"))
		draw_rect(Rect2(-1, -21, 3, 3), Color("c69147"))
		return
	if _available:
		for side: int in [-1, 1]:
			var x: int = -10 if side < 0 else 4
			_goods(Vector2(x, -13))
	if is_processing():
		var t: float = _elapsed / 1.4
		var point := Vector2(roundf(4 * t), roundf(-13 + 19 * t - 7 * sin(t * PI)))
		draw_rect(Rect2(point, Vector2(5, 4)), INK)
		draw_rect(Rect2(point + Vector2.ONE, Vector2(3, 2)), Color("eab566"))
		draw_rect(Rect2(point + Vector2(2, 0), Vector2(1, 4)), Color("fff1a7"))
		draw_rect(Rect2(-5, roundf(3 - 17 * t), 2, 2), Color("ffdf52"))

func _goods(origin: Vector2) -> void:
	var base := Color(String(GOODS[_product][0]))
	var highlight := Color(String(GOODS[_product][1]))
	draw_set_transform(origin)
	draw_rect(Rect2(-1, 0, 8, 2), INK)
	draw_rect(Rect2(0, 0, 6, 1), WOOD)
	if _product == "berries":
		for row: int in 3:
			for col: int in 3 - row:
				var pos := Vector2(2 * col + row, -2 - row * 2)
				draw_rect(Rect2(pos, Vector2(2, 2)), base)
				draw_rect(Rect2(pos, Vector2.ONE), highlight)
	elif _index == 0:
		for pos: Vector2 in [Vector2(0, -3), Vector2(3, -3), Vector2(2, -5)]:
			draw_rect(Rect2(pos, Vector2(3, 2)), base)
			draw_rect(Rect2(pos + Vector2(1, 2), Vector2.ONE), base)
			draw_rect(Rect2(pos + Vector2(1, -1), Vector2(2, 1)), Color("78a439"))
			draw_rect(Rect2(pos, Vector2.ONE), highlight)
	elif _index == 1:
		for y: int in [-5, -2]:
			draw_rect(Rect2(0, y, 5, 2), base)
			draw_rect(Rect2(1, y + 1, 3, 1), highlight)
			draw_rect(Rect2(5, y - 1, 1, 3), base)
			draw_rect(Rect2(1, y, 1, 1), INK)
	elif _product in ["flatbread", "rye loaves"]:
		for y: int in [-2, -4]:
			draw_rect(Rect2(0, y, 6, 2), base)
			draw_rect(Rect2(1, y, 4, 1), highlight)
			if _product == "rye loaves":
				draw_rect(Rect2(3, y, 1, 1), base)
	else:
		for x: int in [0, 3]:
			for y: int in [-5, -2]:
				draw_rect(Rect2(x, y, 3, 2), base)
				draw_rect(Rect2(x + 1, y - 1, 1, 1), highlight)
				draw_rect(Rect2(x, y, 2, 1), highlight)
	draw_set_transform(Vector2.ZERO)
