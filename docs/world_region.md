# Rekala region

The main scene uses a 432 × 340 tile region (3,456 × 2,720 pixels). Rekala has 33 residents in twelve households. Follow the high street through the workshops, inn and market to the river. The northern lane serves the orchard and mill. The southern lane runs past the school, cemetery and strip fields. The layout draws on the lanes, enclosed house plots and cultivation ridges recorded at [Onley](https://historicengland.org.uk/listing/the-list/list-entry/1003900). Five arched stone bridges connect the woodland routes across the river. Outer trails connect the northern crags, southern farms, eastern ruins and reed beds. The region has 40 named destinations and 86 enemies. Raider patrols watch the gate approaches. Wolves and wargs shelter among the trees. Bats, skeletons and zombies lurk near abandoned workshops, barrows and reed beds. Five peaceful sites have jade dials. The closest encounter is along the west road outside the fence. Monsters retain their existing restart behavior.

All saves use the same painted map, scenery and enemy rosters. The existing `world.region_seed` still supports population, interiors and weather. Editing the terrain requires no save reset.

## Finding treasure

Look for paired golden flowers along the edge of a road. The first trail starts near West Toll. Walk off the beaten path and press **E** near a discovery. The name tag appears when you approach a landmark.

- Six hidden chests sit in clearings or among broken rock outcrops.
- Six stone puzzles reveal a chest when you ring the three stones in order. Count their vertical marks. Gold marks ascend and red marks descend. A mistake resets the sequence.
- Four chained chests open after the local guards fall. Guards are tied to the site even if they chase you away from it.
- At High Spring, Hare Well, Hush Spring, Owl Court and Ferryman’s Rest, consult the jade dial to learn the type, compass bearing and straight-line distance of the nearest remaining treasure.

Each chest heals the player and grants one heart shard. Every four shards permanently add one maximum health point in this world. Save revision 4 adds the list of claimed IDs at `world.treasures`. Existing worlds start with an empty list. A failed write leaves the reward unclaimed. Unfinished puzzles and undefeated encounters restart with the scene.

The Sites and Treasures markers in `region.tscn` define the landmarks and caches. Keep treasure IDs stable. `wilderness_discovery.gd` manages location labels, clues and the trail flowers. `wilderness_treasure.gd` owns the interactive objects and resolves rewards through the save coordinator. Run `tools/world/check_region.gd` to test navigation and interactions, including the wrong sequence, guard deaths, dial hints, four health upgrades and a save reload.

## Wilderness quest targets

`RegionLayout.bind()` builds `layout.sites` before actors spawn. Each entry has a stable ID, display title, theme, center, objective anchors and guard roster. For example, a future quest can send the player to search Lost Choir using these lookups.

```gdscript
var site: RegionLayout.Site = layout.sites[&"lost_choir"]
var destination: Vector2 = site.position_for(&"search")
var guards: Dictionary[StringName, StringName] = site.roster
```

- Store the site ID and role (`visit`, `search` or `escort`). Anchors are cells. `position_for` returns outdoor pixels. Resolve locations against the active world layout.
- For a specific guard, store the site ID and local slot. The roster maps each slot to its species. Runtime enemies carry matching `site_id`, `slot` and `species` metadata. The roster describes initial spawns and stays unchanged after deaths. A future quest tracker can subscribe to the matched actor’s `died` signal. Enemy node names and display titles can change.
- A short spur connects each destination to the nearest trail. Keep the final approach grassy and all three anchors clear. Preserve existing IDs and slot assignments when adding sites.
- The five new species share the melee AI and have individual movement, detection and attack timing resources. They have no drop tables yet. Quest generation, acceptance, rewards and progress persistence remain future work.

## Local art setup

Minifantasy art is by **Krishna Palacio**. The public repository excludes the newly purchased raw sheets. Obtain these packs through your own itch.io purchases:

- Forgotten Plains, commercial v3.6
- Towns v3.0
- Towns II v1.5
- Silent Swamp v1.0
- Crafting and Professions v1.0
- Farm v3.0

Keep their ZIPs in one directory, then run:

```bash
"$GODOT" --headless --path . --script res://tools/art/import_world_packs.gd -- /path/to/zips
"$GODOT" --headless --path . --editor --import
```

The importer copies selected original sheets to ignored `assets/art/world_packs/`. No account tokens or purchase URLs are needed or stored. The world displays a setup message if required sheets are unavailable. Import the packs before exporting a playable build. Preserve the downloaded license files; their terms require credit and a project link to the creator upon completion. See [credits](../CREDITS.md).

## Editing the region in Godot 4.7

Open `res://game/world/scenes/region.tscn` for map edits. Save it and run World (F5) to play. Running Region alone shows a static cast without reading the player save. World instances Region with editable children. A tile layer override in World stores an entire copy of that layer and can mask later edits to Region.

### Paint repeated scenery

Select a TileMapLayer, open the TileMap panel and paint or erase with its atlas palette. Use the selection tool to move an area. The grid is eight pixels. Godot recommends [separate tile layers](https://docs.godotengine.org/en/4.7/tutorials/2d/using_tilemaps.html#multiple-tilemaplayers-and-settings) for overlapping art. [Scene tiles](https://docs.godotengine.org/en/4.7/tutorials/2d/using_tilesets.html#using-a-collection-of-scenes) still instantiate every object.

| Layer | Contents |
| --- | --- |
| Ground, Paths, Cobbles, WetGrass, River | Base terrain, roads, soil, paved areas and water |
| GroundDetails, Plants, Debris | Grass, flowers, loose stones and small ground details |
| Overgrowth, Accents | Additional decorations sharing a cell with other plants |
| Crops | Planted beds |
| Fences | Posts, rails and corners with collision. Choose the joint that matches the adjacent rails. |
| Props | Pillars, menhirs, mossy boulders, furnaces, anvils, buckets, racks and shop signs |
| OutdoorProps | Boulders, crates, firewood, sawhorses, logs, lanterns and outdoor furniture with seasonal shading |
| PottedPlants | Pots with seasonal plant shading |
| Outbuildings | Non-enterable barns, sheds and stores |
| Woodland | All trees, including town, orchard and swamp trees. The trunk footprint sets collision and drawing order. |

Select **Woodland** to paint, move or erase any tree. Choose the ForgottenPlainsProps atlas for ordinary and fruit trees or MurkySwampProps for willows. Base tiles center the trunk on the grid. Alternative tiles include mirrored trees and offsets for the orchard rows. Each alternative keeps its trunk collision, shadow and Y sort origin aligned.

The four static prop layers share `game/resources/world/props_tileset.tres`. Pick the atlas in the TileMap palette, then select the whole prop. The base tile sits on the cell baseline. Alternatives preserve off-grid placements and mirrors. Keep each tile’s `anchor`, texture origin, Y sort origin and collision shape aligned. Shadows use the footprint. Furnace and lantern lights follow the painted tile's `kind` and anchor at game start.

The two banks of the river have walkable edges. Center water blocks movement. Place bridge scenes on the eight-pixel grid. Their origin sits two cells west and two cells north of the first bank cell on the deck centerline. World opens the three deck rows and restores collision at the old location when loading.

### Place individual objects

Use the 2D Select tool to move an instance or drag a scene from `res://game/world/scenes/objects/` into Region. Choose an appropriate Node2D folder for the instance. The folders are organizational and use Y sorting. Buildings carry their own collision children. Use the sprite foot as the placement anchor.

- **Houses** contains the school, shops, homes and working windmill. Move the root to move its door and interior exit. Leave Building ID blank for a decorative copy. Keep one instance per existing household ID and one school. A new interior requires a room definition. Shop signs, yard furniture and resident spawns move independently.
- **Residents** contains individual `resident.tscn` instances. Move the sprite to change its initial spawn. A saved resident position, death or active routine can change where the resident appears in play. Leave Resident ID empty for an independent visitor. Make Visitor Data unique before customizing one visitor. A named resident needs one unique ID in the town population.
- **Enemies** contains species scenes. Site ID and Slot identify a specific guard. Leave both empty for a roaming enemy. Keep quest assignments unique.
- **Market** contains the staffed market counters. Keep one counter per Stall Index so vendor and customer positions follow the correct counter.
- **Sites**, **Treasures** and **TownPlaces** hold movable Marker2D nodes. Preserve their metadata IDs. Sites and treasure locations snap to the nearest cell when loaded. A treasure's trail start is a cell coordinate.
- Move BasePlayer in `world.tscn` to change the player start. The inventory and HUD appear during play.

The local art sheets are resolved by `pack_atlas.gd` and `map_object.gd`. Keep the local packs out of version control. The editor uses sprite placements without running AI. At game start, `rekala_region.gd` reads the placed transforms and creates live actors, lights and shadows. `world.gd` starts navigation, interiors, town life, discovery and audio. The cemetery reserves six columns of graves. Leave room for funeral routes inside the fence.

### Village artwork

The original village atlases live in `assets/art/tilesets/towns/`. The pack still supplies the forest and orchard trees, well, windmill, tools and shop signs.

- `rekala.png` contains 18 building exteriors in three rows of six 96 × 72 frames. Building scenes and outbuilding tiles each select their frame and collision shape. Its bottom centre sits on the door. Below the exteriors are the stalls, props, crops, fences and shadows. Rail tiles start at pixel (0, 248) and use four connection bits for the adjacent rails. The original modular cottage patterns remain available separately in `game/resources/world/`.
- `lanes.png` uses 12 columns of 8 × 8 cells. Dirt, cobbles and soil begin at rows 0, 5 and 10. Each surface has four rows of edge tiles and one row of interior variants. Grass fills row 15. Paths extend under cobbles to avoid grass seams at the market.
- `undergrowth.png` adds ground detail below the moving plants and shadows. Rows 0–9 have eight variants per surface, rows 10–13 contain 16 px flower and fern patches, and row 14 is for the market.
- `homesteads.png` supplies room framing, floors, textiles, windows, hearths and furniture. The renderer combines these with the pack’s trade equipment, plants, pictures and smaller props. Interior art uses the same bottom-centre pivot as the village exteriors.

## Pixel grid and lighting

**All visuals must follow the game pixel grid.** A terrain tile measures eight game pixels per side. At integer zoom, each source pixel covers a solid square of display pixels. This also applies to the edges of shadows, lamp falloff, wind displacement, particles and their halos. Use nearest sampling and whole game pixels for drawn effects. Keep camera interpolation independent of this artwork rule.

Use **Preview Hour** on the Region node to inspect the ambient tint. Check moving shadows and local lamps in play. In game, `TownLife` passes the saved clock and the active room’s lighting to `Region/Atmosphere`. Entering a room switches to its daylight or night tint and hides outdoor lights and particles. Leaving stops its firelight animation and restores the outdoor sky immediately. The HUD has its own canvas layer.

- `game/world/region/effects/region_atmosphere.gd` shares materials within one region, caches stepped contact shadows by footprint and adds warm local lights to homes, lanterns and the forge.
- `interior_lighting.gd` uses each room’s window and partition coordinates to clip the sunlight. `sunbeam.gdshader` draws a pane pattern on the floor and a fainter shaft with drifting dust above the furniture. Both passes sample whole game pixels and follow the outdoor sun.
- `firelight.png` uses eight 16 × 16 frames per row for tapers, lanterns, hearths, grates, oven coals and unlit tapers. Flames sort with their furniture. Their light textures use the same nearest-sampled falloff as outdoor lamps. Only the active room updates flicker, at 12 steps per second.
- `projected_shadow.gdshader` projects sprite silhouettes from their feet. It samples at whole game pixel centres, including at diagonal edges. The SunShadows canvas group combines opaque silhouettes before applying daylight opacity once. Contact shading stays separate.
- `woodland.gdshader` applies wind and seasonal color to the tree tiles. `tile_shadows.gd` draws their silhouettes into the shared sun mask.
- `wind.gdshader` bends low vegetation and crops with a passing gust.
- `ambient_motes.gd` draws camera-visible patches of drifting pollen by day and blinking fireflies by night. The river attracts more fireflies.

## Verification

```bash
"$GODOT" --headless --path . --script res://tests/test_runner.gd
"$GODOT" --headless --path . --script res://tools/world/check_region.gd
"$GODOT" --path . --script res://tests/integration/region_effects_test.gd
"$GODOT" --path . --script res://tools/world/capture_region.gd -- /tmp/rekala 2
```

The second check requires the local art. It instantiates the real world with an isolated temporary save and disabled provider endpoints. It checks every resident and all 86 enemies, their animation clips and roster assignments, routes to all 120 quest anchors, walkable bridge decks with closed sides, prop footprints, houses/water, unobstructed spawn spots for each household, open town gates, routes to doors, gathering points, kitchen gardens, the windmill and grave plots, intact swamp crops, the first encounter's distance from the west gate and a nearby enemy's chase decision. It never writes the player's save.

The effects test needs a display and local art. It compares 3× and 6× shadows and night effects against a nearest-neighbour enlargement of a native frame, checks that overlapping cast shadows have the same shade as one shadow, and compares moving crowns and stationary trunks to the original sprites in both orientations.

The capture tool needs a display (omit `--headless`). It renders an overview plus a grid of 1920 × 1080 PNGs at the given camera zoom; pass `x,y` world positions after the zoom to capture specific spots. It uses the same isolated save and freezes actors.
