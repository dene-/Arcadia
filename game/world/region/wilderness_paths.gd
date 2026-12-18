@tool
extends RefCounted

## Each lane is a sequence of bends. The cart ruts out of town fade into
## footpaths. Only the approaches to the bridges pick up traffic again.
var passage: Dictionary[Vector2i, bool] = {}
var tracks: Dictionary[Vector2i, float] = {}
var dirt: Dictionary[Vector2i, bool] = {}
var _spine: Array[Vector2i] = []
var _wear := FastNoiseLite.new()

func build(sites: Dictionary) -> void:
	_wear.seed = 827
	_wear.frequency = 0.083
	# West. The woodcutters follow a gully, then split at a stand of oak.
	_lane([Vector2(-48, 4), Vector2(-54, 4), Vector2(-63, 1), Vector2(-74, 3),
		Vector2(-90, -6), Vector2(-97, -21), Vector2(-114, -30),
		Vector2(-141, -25), Vector2(-169, -38), Vector2(-184, -57)], 39)
	_lane([Vector2(-97, -21), Vector2(-95, -40), Vector2(-82, -58),
		Vector2(-87, -72), Vector2(-112, -88), Vector2(-124, -113),
		Vector2(-142, -121), Vector2(-163, -119)])
	_lane([Vector2(-74, 3), Vector2(-89, 11), Vector2(-97, 30),
		Vector2(-119, 41), Vector2(-147, 38), Vector2(-169, 57)])
	_lane([Vector2(-97, 30), Vector2(-94, 44), Vector2(-107, 70),
		Vector2(-138, 82), Vector2(-153, 114), Vector2(-181, 128)])

	# North. A fork below the ridge leads either to the quarry or the river.
	_lane([Vector2(0, -36), Vector2(0, -41), Vector2(-4, -48),
		Vector2(-17, -55), Vector2(-21, -71), Vector2(-40, -85),
		Vector2(-49, -105), Vector2(-77, -117), Vector2(-95, -138)], 31)
	_lane([Vector2(-21, -71), Vector2(-10, -85), Vector2(6, -91),
		Vector2(24, -85), Vector2(40, -73), Vector2(51, -68),
		Vector2(69, -68), Vector2(84, -74), Vector2(109, -69)])
	_lane([Vector2(6, -91), Vector2(9, -113), Vector2(24, -132),
		Vector2(49, -137), Vector2(58, -137), Vector2(82, -137),
		Vector2(98, -131), Vector2(119, -117), Vector2(145, -119), Vector2(158, -143)])

	# East. Hunters turn off before the marsh and the disused toll station.
	_lane([Vector2(57, 4), Vector2(76, 4), Vector2(86, 7), Vector2(101, 1),
		Vector2(112, -13), Vector2(139, -23), Vector2(151, -42),
		Vector2(174, -47), Vector2(191, -64)], 48)
	_lane([Vector2(139, -23), Vector2(141, -46), Vector2(125, -66),
		Vector2(129, -87), Vector2(116, -99)])
	_lane([Vector2(101, 1), Vector2(109, 14), Vector2(129, 22),
		Vector2(144, 43), Vector2(168, 48), Vector2(177, 69)])

	# South. The drovers' way follows grazing land before breaking up in reed beds.
	_lane([Vector2(0, 51), Vector2(-1, 57), Vector2(-12, 65),
		Vector2(-15, 79), Vector2(-34, 96), Vector2(-64, 114),
		Vector2(-88, 117), Vector2(-99, 132)], 29)
	_lane([Vector2(-15, 79), Vector2(-9, 87), Vector2(9, 90),
		Vector2(27, 80), Vector2(46, 82), Vector2(59, 76),
		Vector2(78, 76), Vector2(92, 73), Vector2(111, 82), Vector2(121, 98)])
	_lane([Vector2(9, 90), Vector2(21, 107), Vector2(23, 124),
		Vector2(39, 137), Vector2(53, 137), Vector2(70, 137),
		Vector2(89, 129), Vector2(106, 122), Vector2(139, 126), Vector2(166, 146)])

	# Spurs stop at a site's edge. The final few steps are open ground.
	for site: RegionLayout.Site in sites.values():
		var closest := _spine[0]
		for point: Vector2i in _spine:
			if point.distance_squared_to(site.center) < closest.distance_squared_to(site.center):
				closest = point
		var delta := Vector2(site.center - closest)
		var shoulder := delta.orthogonal() * (0.18 if site.center.x % 2 == 0 else -0.18)
		_lane([Vector2(closest), Vector2(closest) + delta * 0.56 + shoulder,
			Vector2(site.center)], 0, true)

func _lane(points: Array[Vector2], cart_length: int = 0, spur: bool = false) -> void:
	var previous := Vector2i(points[0])
	var distance := 0.0
	for i: int in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var steps := maxi(1, ceili(a.distance_to(b) * 2.0))
		for j: int in range(steps + 1):
			var p := a.cubic_interpolate(b, points[maxi(i - 1, 0)],
				points[mini(i + 2, points.size() - 1)], float(j) / steps)
			var cell := Vector2i(p.round())
			if cell == previous and j != 0:
				continue
			distance += cell.distance_to(previous)
			previous = cell
			if RegionLayout.TOWN.has_point(cell):
				continue
			if not spur:
				_spine.append(cell)
			# Keep clearance independent of visible wear. Diagonals need both
			# adjacent cardinal cells for the outdoor navigation grid.
			for offset: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT,
					Vector2i.UP, Vector2i.DOWN]:
				passage[cell + offset] = true
			if spur and p.distance_to(points[-1]) < 5.0:
				continue
			var wear := _wear.get_noise_2dv(cell)
			var crossing := absi(cell.x - RegionLayout.river_left_at(cell.y) - 4) <= 11 \
				and cell.y in RegionLayout.BRIDGES
			var cart := cart_length > 0 and distance < 10
			if cart or crossing:
				dirt[cell] = true
				for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if not RegionLayout.TOWN.has_point(cell + offset):
						dirt[cell + offset] = true
			elif wear > -0.48 and not dirt.has(cell):
				var strength := clampf(0.47 + wear * 0.72, 0.12, 0.84)
				if distance < cart_length:
					strength = lerpf(0.94, strength, smoothstep(10, cart_length, distance))
				tracks[cell] = strength * (0.65 if spur else 1.0)
