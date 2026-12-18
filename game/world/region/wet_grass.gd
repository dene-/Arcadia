@tool
extends TileMapLayer

## The licensed sheet stays local. Keep the saved atlas editable without the pack.
func _ready() -> void:
	const SHEET := RegionArt.ROOT + "Minifantasy_MurkySwampGrassToGrass.png"
	if ResourceLoader.exists(SHEET):
		var atlas: TileSetAtlasSource = tile_set.get_source(0)
		atlas.texture = load(SHEET)
