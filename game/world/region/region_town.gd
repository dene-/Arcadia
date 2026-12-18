@tool

class_name RegionTown
extends RefCounted

## Perimeter fence lines, in terrain cells.
const FENCE_TOP: int = -34
const FENCE_BOTTOM: int = 50
const FENCE_LEFT: int = -46
const FENCE_RIGHT: int = 56
## Cemetery enclosure and the opening onto the burial lane.
const CEMETERY := Rect2i(-38, 28, 24, 22)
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
