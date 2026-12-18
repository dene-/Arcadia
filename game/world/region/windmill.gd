@tool
extends AnimatedSprite2D

const SHEET := RegionArt.ROOT + "Minifantasy_TownsIIWindmillFrames.png"

func _validate_property(property: Dictionary) -> void:
	if property.name == "sprite_frames":
		property.usage = PROPERTY_USAGE_NONE

func _ready() -> void:
	centered = false
	sprite_frames = SpriteFrames.new()
	if not ResourceLoader.exists(SHEET):
		return
	var texture: Texture2D = load(SHEET)
	var frame_size := Vector2(texture.get_width() / 8.0, texture.get_height())
	var used: Rect2i = texture.get_image().get_region(Rect2i(Vector2i.ZERO, frame_size)).get_used_rect()
	offset = Vector2(-frame_size.x * 0.5, -used.end.y).round()
	for index: int in range(2):
		var frame := AtlasTexture.new()
		frame.atlas = texture
		frame.region = Rect2(Vector2(index * frame_size.x, 0), frame_size)
		sprite_frames.add_frame(&"default", frame)
	sprite_frames.set_animation_speed(&"default", 2.0)
	play()
