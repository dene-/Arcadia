@tool

class_name RegionTerrain
extends RefCounted

## Terrain transitions and reusable patterns are separate from placement rules.
const PLAINS: TileSet = preload("res://game/resources/world/plains_tileset.tres")
const TILE_TEXTURE: Texture2D = preload("res://assets/art/tilesets/forgotten_plains/Minifantasy_ForgottenPlainsTiles.png")

const UNDERGROWTH: Texture2D = preload("res://assets/art/tilesets/towns/undergrowth.png")
enum Detail { GRASS, FLOWERS, FERN, RUSH, TWIG, LEAVES, GRAVEL, ROCKS, STRAW, TRACK }

const MARKET_ROW: int = 14

const LANES: Texture2D = preload("res://assets/art/tilesets/towns/lanes.png")
## Atlas order. Bits run NW to SE, including the centre. Disconnected diagonals are ignored.
const MASKS: Array[int] = [
	18, 26, 58, 50, 442, 59, 62, 250, 27, 191, 63, 54,
	146, 154, 186, 178, 155, 255, 447, 182, 219, 254, 0, 446,
	144, 152, 184, 176, 218, 507, 510, 434, 251, 511, 443, 438,
	16, 24, 56, 48, 190, 248, 440, 187, 216, 504, 506, 432,
]

var _vegetation: ShaderMaterial

func build(parent: Node2D, layout: RegionLayout, vegetation: ShaderMaterial = null,
		masonry: ShaderMaterial = null) -> void:
	_vegetation = vegetation
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(8, 8)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = LANES
	atlas.texture_region_size = tiles.tile_size
	for y: int in range(16):
		for x: int in range(12):
			atlas.create_tile(Vector2i(x, y))
	tiles.add_source(atlas, 0)
	var ground := _layer(parent, tiles, "Ground", -12)
	var rng := RandomNumberGenerator.new()
	rng.seed = layout.region_seed
	for y: int in range(RegionLayout.BOUNDS.position.y, RegionLayout.BOUNDS.end.y):
		for x: int in range(RegionLayout.BOUNDS.position.x, RegionLayout.BOUNDS.end.x):
			ground.set_cell(Vector2i(x, y), 0, Vector2i(rng.randi_range(0, 11), 15))
	# Run earth beneath the entire market so worn cobble edges never reveal grass seams.
	var paths := _layer(parent, tiles, "Paths", -11)
	var paved: Dictionary[Vector2i, bool] = {}
	var dirt: Dictionary[Vector2i, bool] = layout.roads.duplicate()
	for cell: Vector2i in layout.stone:
		paved[cell] = true
		dirt[cell] = true
	var soil: Dictionary[Vector2i, bool] = {}
	for field: Rect2i in [RegionTown.FIELD] + RegionTown.GARDENS:
		for y: int in range(field.position.y, field.end.y):
			for x: int in range(field.position.x, field.end.x):
				soil[Vector2i(x, y)] = true
	_surface(paths, dirt, 0)
	var cobbles := _layer(parent, tiles, "Cobbles", -10)
	cobbles.material = masonry
	_surface(cobbles, paved, 5)
	_surface(paths, soil, 10)
	_build_swamp(parent, layout)
	_build_river(parent, layout)
	_footpaths(parent, layout)
	_ground_details(parent, layout, tiles, paved, soil)
	_build_boundary(parent)

# Wind and traffic leave pale, ragged scuffs between the last stretches of
# bare earth. Batch the overlapping stamps in one draw below the vegetation.
func _footpaths(parent: Node2D, layout: RegionLayout) -> void:
	var stamps := MultiMesh.new()
	stamps.transform_format = MultiMesh.TRANSFORM_2D
	stamps.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(16, 16)
	stamps.mesh = quad
	stamps.instance_count = layout.tracks.size()
	var index := 0
	for cell: Vector2i in layout.tracks:
		var roll := absi(hash(cell))
		var jitter := Vector2(roll % 3 - 1, (roll >> 4) % 3 - 1)
		var center := Vector2(cell * 8) + Vector2(4, 4) + jitter
		stamps.set_instance_transform_2d(index, Transform2D((roll % 4) * PI / 2.0, center))
		var tint := Color("bd9554") if not RegionLayout.is_swamp(cell) else Color("968858")
		tint.a = layout.tracks[cell]
		stamps.set_instance_color(index, tint)
		index += 1
	var mask := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for y: int in 16:
		for x: int in 16:
			var radius := Vector2(x, y).distance_to(Vector2(7.5, 7.5))
			var fleck := float(absi(hash(Vector2i(x, y))) % 100) / 100.0
			if radius < 3.0 + 5.0 * fleck:
				mask.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.4 + fleck * 0.6))
	var trail := MultiMeshInstance2D.new()
	trail.name = "Footpaths"
	trail.z_index = -9
	trail.multimesh = stamps
	trail.texture = ImageTexture.create_from_image(mask)
	parent.add_child(trail)

# One static layer beneath the bridge, crops, cast shadows and swaying plants. Sample
# patches independently of world generation so dressing never changes spawns or routes.
func _ground_details(parent: Node2D, layout: RegionLayout, tiles: TileSet,
		paved: Dictionary[Vector2i, bool], soil: Dictionary[Vector2i, bool]) -> void:
	var atlas := TileSetAtlasSource.new()
	atlas.texture = UNDERGROWTH
	atlas.texture_region_size = tiles.tile_size
	for row: int in Detail.size():
		for column: int in 8:
			atlas.create_tile(Vector2i(column, row))
	# The two rows below the small details are double-width flower and fern clumps.
	for row: int in [10, 12]:
		for column: int in [0, 2, 4, 6]:
			atlas.create_tile(Vector2i(column, row), Vector2i(2, 2))
	for column: int in 8:
		atlas.create_tile(Vector2i(column, MARKET_ROW))
	tiles.add_source(atlas, 1)
	var layer := _layer(parent, tiles, "GroundDetails", -9)
	var shade: Dictionary[Vector2i, bool] = {}
	for tree: Dictionary in layout.trees:
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.ZERO, Vector2i.DOWN, Vector2i(-1, 1)]:
			shade[tree.cell + offset] = true
	var patches := FastNoiseLite.new()
	patches.seed = layout.region_seed
	patches.frequency = 0.095
	var bounds := RegionLayout.BOUNDS.grow(-1)
	for y: int in range(bounds.position.y, bounds.end.y):
		var river: int = RegionLayout.river_left_at(y) + 4
		for x: int in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			var bank: int = absi(x - river)
			if bank <= 5 or soil.has(cell):
				continue
			var roll: int = absi(hash(Vector3i(x, y, layout.region_seed)))
			if paved.has(cell):
				if roll % 100 < 9:
					layer.set_cell(cell, 1, Vector2i((roll >> 8) % 4, MARKET_ROW))
				continue
			if layout.tracks.has(cell) and not layout.roads.has(cell):
				var mark := Detail.TRACK if roll % 3 != 0 else Detail.GRAVEL
				layer.set_cell(cell, 1, Vector2i((roll >> 8) % 8, mark))
				continue
			var patch: float = patches.get_noise_2d(x, y)
			var road: bool = layout.roads.has(cell)
			if roll % 100 >= (14.0 if road else 24.0 + patch * 46.0):
				continue
			var choice: int = (roll >> 8) % 10
			if not road and bank > 9 and patch > 0.02 and choice == 0 \
					and not _touches_path(cell, layout, paved, soil):
				var flowers: bool = not shade.has(cell) and not RegionLayout.is_swamp(cell)
				layer.set_cell(cell, 1, Vector2i(((roll >> 16) % 4) * 2, 10 if flowers else 12))
				continue
			var kind: int = Detail.GRASS
			if road:
				kind = Detail.GRAVEL if choice < 4 else Detail.TRACK
			elif bank <= 8 or RegionLayout.is_swamp(cell):
				kind = Detail.RUSH if choice < 6 else Detail.FERN
			elif shade.has(cell):
				kind = Detail.TWIG if choice < 3 else Detail.LEAVES
			elif RegionTown.FIELD.grow(3).has_point(cell):
				kind = Detail.STRAW
			elif choice < 2:
				kind = Detail.ROCKS
			elif choice < 5:
				kind = Detail.FLOWERS if patch > 0.24 else Detail.FERN
			layer.set_cell(cell, 1, Vector2i((roll >> 16) % 8, kind))

	# Splash marks below the bucket and a few dropped apples at the stalls.
	var well: Vector2i = layer.local_to_map(RegionTown.WELL)
	layer.set_cell(well + Vector2i.LEFT, 1, Vector2i(4, MARKET_ROW))
	layer.set_cell(well + Vector2i.DOWN, 1, Vector2i(5, MARKET_ROW))
	for index: int in RegionTown.STALL_OFFSETS.size():
		var foot: Vector2 = RegionLayout.TOWN_PLACES.market + RegionTown.STALL_OFFSETS[index]
		layer.set_cell(layer.local_to_map(foot + Vector2(-9, 4)), 1, Vector2i(6 + index % 2, MARKET_ROW))

func _touches_path(cell: Vector2i, layout: RegionLayout, paved: Dictionary[Vector2i, bool],
		soil: Dictionary[Vector2i, bool]) -> bool:
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var other := cell + Vector2i(x, y)
			if layout.roads.has(other) or paved.has(other) or soil.has(other):
				return true
	return false

func _layer(parent: Node2D, tiles: TileSet, label: String, depth: int) -> TileMapLayer:
	var layer := TileMapLayer.new()
	if label != "Cobbles":
		layer.material = _vegetation
	layer.name = label
	layer.tile_set = tiles
	layer.z_index = depth
	parent.add_child(layer)
	return layer

func _surface(layer: TileMapLayer, cells: Dictionary[Vector2i, bool], row: int) -> void:
	for cell: Vector2i in cells:
		var index: int = MASKS.find(_mask(cells, cell))
		if index == 33:
			index = 48 + absi(hash(cell)) % 12
		layer.set_cell(cell, 0, Vector2i(index % 12, row + floori(index / 12.0)))

func _mask(cells: Dictionary[Vector2i, bool], cell: Vector2i) -> int:
	var bits: int = 0
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			bits <<= 1
			if not cells.has(cell + Vector2i(x, y)):
				continue
			if x * y != 0 and (not cells.has(cell + Vector2i(x, 0)) \
					or not cells.has(cell + Vector2i(0, y))):
				continue
			bits |= 1
	return bits

func _build_swamp(parent: Node2D, layout: RegionLayout) -> void:
	var swamp := TileMapLayer.new()
	swamp.name = "WetGrass"
	swamp.z_index = -9
	swamp.tile_set = TileSet.new()
	swamp.tile_set.tile_size = Vector2i(8, 8)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = load(RegionArt.ROOT + "Minifantasy_MurkySwampGrassToGrass.png")
	atlas.texture_region_size = Vector2i(8, 8)
	for y: int in range(3):
		for x: int in range(3):
			atlas.create_tile(Vector2i(x, y))
	swamp.tile_set.add_source(atlas, 0)
	parent.add_child(swamp)
	# A broad continuous biome with rounded, staggered borders; paths remain exposed.
	var cells: Dictionary[Vector2i, bool] = {}
	for y: int in range(26, RegionLayout.BOUNDS.end.y):
		for x: int in range(68, RegionLayout.BOUNDS.end.x):
			var cell := Vector2i(x, y)
			if RegionLayout.is_swamp(cell) and not layout.roads.has(cell):
				cells[cell] = true
	for cell: Vector2i in cells:
		var tx: int = 1
		var ty: int = 1
		if not cells.has(cell + Vector2i.LEFT): tx = 0
		elif not cells.has(cell + Vector2i.RIGHT): tx = 2
		if not cells.has(cell + Vector2i.UP): ty = 0
		elif not cells.has(cell + Vector2i.DOWN): ty = 2
		swamp.set_cell(cell, 0, Vector2i(tx, ty))

func _build_river(parent: Node2D, layout: RegionLayout) -> void:
	var water := TileMapLayer.new()
	water.name = "River"
	water.z_index = -8
	water.tile_set = TileSet.new()
	water.tile_set.tile_size = Vector2i(8, 8)
	water.tile_set.add_terrain_set()
	water.tile_set.add_terrain(0)
	water.tile_set.set_terrain_name(0, 0, "Water")
	water.tile_set.add_terrain(0)
	water.tile_set.set_terrain_name(0, 1, "Grass")
	var atlas := TileSetAtlasSource.new()
	atlas.texture = TILE_TEXTURE
	atlas.texture_region_size = Vector2i(8, 8)
	water.tile_set.add_source(atlas, 0)
	var original: TileSetAtlasSource = PLAINS.get_source(1)
	atlas.create_tile(Vector2i(1, 1))
	_copy_terrain(original.get_tile_data(Vector2i(1, 1), 0), atlas.get_tile_data(Vector2i(1, 1), 0))
	# The pack's water and dirt shores share the same corner/side layout.
	for y: int in range(3, 8):
		for x: int in range(25, 28):
			var cell := Vector2i(x, y)
			atlas.create_tile(cell)
			_copy_terrain(original.get_tile_data(Vector2i(x - 18, y), 0), atlas.get_tile_data(cell, 0))
			atlas.set_tile_animation_columns(cell, 2)
			atlas.set_tile_animation_separation(cell, Vector2i(3, 0))
			atlas.set_tile_animation_frames_count(cell, 2)
			atlas.set_tile_animation_speed(cell, 2.0)
	parent.add_child(water)
	var cells: Array[Vector2i] = []
	for y: int in range(RegionLayout.BOUNDS.position.y, RegionLayout.BOUNDS.end.y):
		var left: int = RegionLayout.river_left_at(y)
		for x: int in range(left - 2, left + 11):
			water.set_cell(Vector2i(x, y), 0, Vector2i(1, 1))
			if layout.is_water(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
		if not layout.is_bridge(Vector2i(left, y)):
			RegionArt.barrier(parent, Vector2((left + 4.5) * 8, y * 8 + 4), Vector2(56, 8))
	water.set_cells_terrain_connect(cells, 0, 0)
	# The temporary grass neighbours guide shore selection only.
	for cell: Vector2i in water.get_used_cells_by_id(0, Vector2i(1, 1)):
		water.erase_cell(cell)
	for bridge: int in RegionLayout.BRIDGES:
		_build_bridge(parent, bridge)

func _copy_terrain(source: TileData, target: TileData) -> void:
	target.terrain_set = 0
	target.terrain = source.terrain
	for bit: int in [0, 3, 4, 7, 8, 11, 12, 15]:
		target.set_terrain_peering_bit(bit, source.get_terrain_peering_bit(bit))

## The pack's arched stone bridge spans the 13-cell river corridor exactly. The deck is
## the three rows around `row`; the front parapet is drawn in front of walkers.
func _build_bridge(parent: Node2D, row: int) -> void:
	var left: int = RegionLayout.river_left_at(row)
	var art := RegionArt.new()
	var origin := Vector2((left - 2) * 8, (row - 2) * 8)
	var bridge := Sprite2D.new()
	bridge.name = "Bridge%s" % row
	bridge.centered = false
	bridge.texture = art.texture(RegionArt.BRIDGE)
	bridge.region_enabled = true
	bridge.region_rect = Rect2(104, 8, 104, 48)
	bridge.position = origin
	bridge.z_index = -7
	parent.add_child(bridge)
	var parapet := Sprite2D.new()
	parapet.name = "Parapet%s" % row
	parapet.centered = false
	parapet.texture = bridge.texture
	parapet.region_enabled = true
	parapet.region_rect = Rect2(104, 32, 104, 8)
	parapet.position = origin + Vector2(0, 32)
	parapet.offset = Vector2(0, -8)
	parent.add_child(parapet)
	# The river barrier closes the rows beyond the deck; this closes the parapet itself.
	RegionArt.barrier(parent, Vector2((left + 4.5) * 8, row * 8 + 14), Vector2(72, 4))
	RegionArt.barrier(parent, Vector2((left + 4.5) * 8, row * 8 - 10), Vector2(72, 4))

func _build_boundary(parent: Node2D) -> void:
	var bounds := Rect2(RegionLayout.BOUNDS.position * 8, RegionLayout.BOUNDS.size * 8)
	RegionArt.barrier(parent, Vector2(bounds.position.x - 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(bounds.end.x + 4, 0), Vector2(8, bounds.size.y))
	RegionArt.barrier(parent, Vector2(0, bounds.position.y - 4), Vector2(bounds.size.x, 8))
	RegionArt.barrier(parent, Vector2(0, bounds.end.y + 4), Vector2(bounds.size.x, 8))
