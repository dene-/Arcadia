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

`RegionLayout._frontier` defines outlying sites and secret locations. Keep treasure IDs stable. `wilderness_discovery.gd` manages location labels, clues and the trail flowers. `wilderness_treasure.gd` owns the interactive objects and resolves rewards through the save coordinator. Run `tools/world/check_region.gd` to test navigation and interactions, including the wrong sequence, guard deaths, dial hints, four health upgrades and a save reload.

## Wilderness quest targets

`RegionLayout._init()` builds `layout.sites` before actors spawn. Each entry has a stable ID, display title, theme, center, objective anchors and guard roster. For example, a future quest can send the player to search Lost Choir using these lookups.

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

## Editing and extension

- Open `game/world/scenes/region.tscn` to paint Ground, Paths, Cobbles, WetGrass, River and GroundDetails. Save the scene to update every instance. The World scene also exposes these children for local overrides. Use one editing location per layer because an override stores the entire layer.
- `game/world/region/region_layout.gd` holds landmarks, encounter rosters and bridge locations. Surface queries read the painted layers. `game/resources/world/rekala_scenery.tres` stores trees, details, props and ground cover in eight-pixel cells.
- The River tileset carries water collision. Use the walkable alternative under the three rows of each bridge deck. If moving a crossing, also move its entry in `RegionLayout.BRIDGES` and restore solid water under the old deck.
- `region_town.gd` places buildings, trade signs, yards, stalls and residents. Kitchen plots have gates, while the grain strips follow the slope in the open. Roads cut gaps in the fences. Keep household doors clear for interior transitions and NPC spawns.
- `region_art.gd`: cached atlas textures and the named prop catalog (`PROPS`: sheet, region, collision footprint; `GROUND_COVER`: sheet, region). Every region is whole 8 px cells around one complete sprite; footprints are in sprite-local pixels and art and collision share the footprint's bottom-centre as their origin. `prop()` registers outdoor silhouettes with the atmosphere and can mirror a prop around its footprint. Standalone props use the pack's supplied shadows. Trees sort at their feet and collide at their trunks; the windmill uses a polygon matching its base. Ground cover draws below actors and never collides.
- `rekala_region.gd` adds bridges, scenery, actors, lighting and gameplay services under the existing Region node when the world opens. Reopen World to refresh those placements after changing the map.
- `game/world/life/town_cemetery.gd` owns the reserved grave plots, headstones and name labels. Keep the six columns of plots accessible from the east gate.

### Village artwork

The original village atlases live in `assets/art/tilesets/towns/`. The pack still supplies the forest and orchard trees, well, windmill, tools and shop signs.

- `rekala.png` contains 18 building exteriors in three rows of six 96 × 72 frames. Each building's zero-based `art` slot selects a frame. Its bottom centre sits on the door, and its collision width is `40 + 8 × extra` pixels. Below the exteriors are the stalls, props, crops, fences and shadows. Rail tiles start at pixel (0, 248) and use the four connection bits in `RegionArt.fence`. The original modular cottage patterns remain available separately in `game/resources/world/`.
- `lanes.png` uses 12 columns of 8 × 8 cells. Dirt, cobbles and soil begin at rows 0, 5 and 10. Each surface has four rows of edge tiles and one row of interior variants. Grass fills row 15. Paths extend under cobbles to avoid grass seams at the market.
- `undergrowth.png` adds ground detail below the moving plants and shadows. Rows 0–9 have eight variants per surface, rows 10–13 contain 16 px flower and fern patches, and row 14 is for the market.
- `homesteads.png` supplies room framing, floors, textiles, windows, hearths and furniture. The renderer combines these with the pack’s trade equipment, plants, pictures and smaller props. Interior art uses the same bottom-centre pivot as the village exteriors.

Both Region and World show the town, forest and static NPC and enemy sprites in the editor without AI, provider calls or access to the player save. The World HUD and inventory appear only during gameplay. Running Region alone opens a scenery preview. Runtime enemies are named `Enemy00`, `Enemy01`, etc. beneath `World/Region` in the Remote tree.

Homes and the school have interiors. Barns and stores are exterior scenery.

### Pixel grid and lighting

**All visuals must follow the game pixel grid.** A terrain tile measures eight game pixels per side. At integer zoom, each source pixel covers a solid square of display pixels. This also applies to the edges of shadows, lamp falloff, wind displacement, particles and their halos. Use nearest sampling and whole game pixels for drawn effects. Keep camera interpolation independent of this artwork rule.

Use **Preview Hour** on the Region node to inspect the light at different times without changing a save. In game, `TownLife` passes the saved clock and the active room’s lighting to `Region/Atmosphere`. Entering a room switches to its daylight or night tint and hides outdoor lights and particles. Leaving stops its firelight animation and restores the outdoor sky immediately. The HUD has its own canvas layer.

- `game/world/region/effects/region_atmosphere.gd` shares materials within one region, caches stepped contact shadows by footprint and adds warm local lights to homes, lanterns and the forge.
- `interior_lighting.gd` uses each room’s window and partition coordinates to clip the sunlight. `sunbeam.gdshader` draws a pane pattern on the floor and a fainter shaft with drifting dust above the furniture. Both passes sample whole game pixels and follow the outdoor sun.
- `firelight.png` uses eight 16 × 16 frames per row for tapers, lanterns, hearths, grates, oven coals and unlit tapers. Flames sort with their furniture. Their light textures use the same nearest-sampled falloff as outdoor lamps. Only the active room updates flicker, at 12 steps per second.
- `projected_shadow.gdshader` projects sprite silhouettes from their feet. It samples at whole game pixel centres, including at diagonal edges. The SunShadows canvas group combines opaque silhouettes before applying daylight opacity once. Contact shading stays separate.
- `canopy.gdshader` moves each tree crown as a unit by up to one game pixel in either direction. The lowest seven pixels above the anchor stay fixed. Preserve the signed atlas width when compensating for mirrored trunks.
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
