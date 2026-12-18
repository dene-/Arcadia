extends Node2D

## One shared HUD tag for landmarks and treasure feedback.
const Treasure = preload("res://game/world/region/wilderness_treasure.gd")
var layout: RegionLayout
var player: BasePlayer
var tag: Label
var timer: Timer
var current: StringName
var last_cell := Vector2i.MAX

## The dial at each peaceful site points to the nearest unclaimed chest.
class Dial extends BuildingDoor:
	func can_interact(actor: Node2D) -> bool:
		return actor is BasePlayer and actor.world_space == &"outdoors"

	func _draw() -> void:
		var ink := Color("292234")
		var jade := Color("57e3bd")
		draw_rect(Rect2(-5, -2, 10, 3), Color(0.08, 0.06, 0.12, 0.4))
		draw_rect(Rect2(-4, -4, 8, 4), ink)
		draw_rect(Rect2(-2, -9, 4, 7), ink)
		draw_rect(Rect2(-1, -8, 2, 6), Color("a79685"))
		for y: int in range(-5, 6):
			var w := 5 - absi(y)
			draw_rect(Rect2(-w, y - 11, 2 * w + 1, 1), ink)
			if w >= 2:
				draw_rect(Rect2(2 - w, y - 11, 2 * w - 3, 1), jade)
		draw_rect(Rect2(0, -13, 1, 3), Color.WHITE)

func build(region: RegionLayout, hero: BasePlayer, saves: NpcSaveCoordinator,
		sky: RegionAtmosphere) -> void:
	layout = region
	player = hero
	y_sort_enabled = true
	var hud := CanvasLayer.new()
	add_child(hud)
	tag = Label.new()
	tag.theme = preload("res://assets/art/ui/theme.tres")
	tag.theme_type_variation = &"HudTag"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tag.offset_top = 22
	tag.hide()
	hud.add_child(tag)
	timer = Timer.new()
	timer.one_shot = true
	timer.timeout.connect(tag.hide)
	add_child(timer)
	if not saves.save_game.treasures.is_empty():
		player.apply_heart_shards(saves.save_game.treasures.size())
	for id: StringName in layout.secrets:
		var secret := layout.secrets[id]
		var cache := Treasure.new()
		cache.name = id
		cache.position = Vector2(secret.cell * 8)
		cache.y_sort_enabled = true
		add_child(cache)
		var guards: Array[BaseNpc] = []
		if secret.mode == &"guard":
			for actor: BaseNpc in get_tree().get_nodes_in_group(&"enemies"):
				if actor.get_meta(&"site_id", &"") == id and actor.get_parent() == get_parent():
					guards.append(actor)
		cache.build(id, secret.mode, saves, guards)
		cache.message.connect(_show)

	for site: RegionLayout.Site in layout.sites.values():
		if site.roster.is_empty():
			var dial := Dial.new()
			dial.name = "Dial_" + String(site.id)
			dial.label = "Seek a shard"
			dial.position = site.position_for(&"visit")
			dial.used.connect(_seek.bind(site.center, saves.save_game))
			add_child(dial)
			sky.lamp(dial.position - Vector2(0, 10), 30)

func _seek(_actor: BasePlayer, origin: Vector2i, save: NpcWorldSave) -> void:
	var nearest := INF
	var delta := Vector2.ZERO
	var clue := ""
	for id: StringName in layout.secrets:
		if String(id) in save.treasures:
			continue
		var secret := layout.secrets[id]
		var offset := Vector2(secret.cell - origin)
		if offset.length() < nearest:
			nearest = offset.length()
			delta = offset
			clue = {&"guard": "Guards", &"chime": "Chimes", &"trail": "Gold flowers"}[secret.mode]
	if clue.is_empty():
		_show("All shards found!")
	else:
		var compass := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
		var bearing: String = compass[posmod(roundi(delta.angle() * 4.0 / PI), 8)]
		_show("%s   %s   %d tiles" % [clue, bearing, roundi(nearest)])
	timer.start(5.0)

func _physics_process(_delta: float) -> void:
	if player.world_space != &"outdoors" or player.is_input_blocked():
		tag.hide()
		return
	var cell := Vector2i((player.position / 8).round())
	if cell == last_cell:
		return
	last_cell = cell
	if current != &"" and cell.distance_squared_to(layout.sites[current].center) <= 144:
		return
	current = &""
	for id: StringName in layout.sites:
		var site := layout.sites[id]
		if cell.distance_squared_to(site.center) <= 81:
			current = id
			if timer.is_stopped():
				_show(site.title)
			break

func _show(text: String) -> void:
	tag.text = text
	tag.reset_size()
	tag.position.x = floorf((get_viewport_rect().size.x - tag.size.x) / 2.0)
	tag.show()
	timer.start(2.5)

func _draw() -> void:
	if layout == null:
		return
	for cell: Vector2i in layout.trail_marks:
		var foot := Vector2(cell * 8)
		for offset: Vector2 in [Vector2(-2, 0), Vector2(2, -2)]:
			var p := foot + offset
			draw_rect(Rect2(p, Vector2(1, 3)), Color("32533a"))
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 1)), Color("ffac2d"))
			draw_rect(Rect2(p - Vector2(0, 2), Vector2(1, 3)), Color("fff688"))
