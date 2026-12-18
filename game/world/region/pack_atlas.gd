@tool
extends AtlasTexture

## Supply an optional local sheet before Godot reads the atlas tile definitions.
## Save only its filename so the shared TileSet doesn't gain a hard pack dependency.
@export_storage var sheet: String:
	set(value):
		sheet = value
		var path := RegionArt.ROOT + sheet
		if ResourceLoader.exists(path):
			atlas = load(path)
		else:
			var placeholder := PlaceholderTexture2D.new()
			placeholder.size = Vector2(512, 512)
			atlas = placeholder

func _validate_property(property: Dictionary) -> void:
	if property.name == "atlas":
		property.usage = PROPERTY_USAGE_NONE
