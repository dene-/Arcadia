@tool
extends Sprite2D

## A placed sprite owns its collision. Optional art sheets stay local.
@export_storage var sheet: String
@export_enum("detail", "buildings", "canopy")
var surface := "detail"
## One entrance per household. Leave empty for a decorative building.
@export var building_id: String
@export_range(-1, 2) var stall_index := -1
@export var light_offset: Vector2
@export var light_radius: float

## The editor must not serialize local texture references or generated stall images
## as overrides on every placed instance.
func _validate_property(property: Dictionary) -> void:
	if property.name == "texture":
		if not sheet.is_empty() or stall_index >= 0 or texture is ImageTexture:
			property.usage = PROPERTY_USAGE_NONE

func _ready() -> void:
	if not sheet.is_empty():
		var path := RegionArt.ROOT + sheet
		if ResourceLoader.exists(path):
			texture = load(path)
		if has_node("Parapet"):
			$Parapet.texture = texture
	elif stall_index >= 0:
		var display := preload("res://game/world/region/market_display.gd").new()
		display.setup(self, stall_index, RegionArt.REKALA.get_image())

## Attach shared effects after all placed transforms and the region sky are ready.
func apply_effects(art: RegionArt) -> void:
	var sky := art.atmosphere
	var foot := sky.to_local(global_position)
	match surface:
		"buildings": material = sky.buildings
		"canopy": material = sky.canopy
		_: material = art.detail
	if not building_id.is_empty():
		sky.windows(self)
	if light_radius > 0.0:
		sky.lamp(foot + light_offset, light_radius)
	var base := get_node_or_null("Base/CollisionShape2D") as CollisionShape2D
	if base != null:
		var shape := base.shape as RectangleShape2D
		if shape != null:
			sky.cast(self, shape.size)
