# Arcadia agent guide

Arcadia is a top-down pixel RPG targeting **Godot 4.7.1**. The project root contains
`project.godot`. The main scene is `res://game/world/scenes/world.tscn`.

## Start here

- Before planning, editing, reviewing, documenting or validating Godot files, read
  [the local Godot skill](.github/skills/godot-gdscript/SKILL.md). Open the file directly
  if your client cannot load skills. The Codex entry in `.agents/skills/` links to this
  same folder. Use typed GDScript for gameplay, UI and Godot tests.
- Check `git status -sb`, the current branch and any nested instructions. Preserve unrelated
  work. Follow the branch workflow below before implementing changes.
- Keep secrets, dependencies, `.godot/` and licensed `assets/art/world_packs/` local.
  Preserve player saves. Use isolated fixtures and mocked providers for automated tests.
  A live evaluation or a reset of player data needs an explicit request.

## Project boundaries

- Preserve actor children `AnimatedSprite2D`, `HitBox`, `HitBox/CollisionShape2D`, `HurtBox`
  and `StateMachine`. Shared mechanics belong in `BaseActor`. Put player input, charge
  attacks and player tuning access in `BasePlayer`. Keep NPC patrol, dialog sources,
  interaction, blood particles and hurt knockback in `BaseNpc`. States call narrow actor
  methods. Define Input Map actions in `project.godot`.
- Keep `/root/DialogManager` focused on dialog UI. Add helpers under `game/ui/dialog/`.
  See [actor and dialog recipes](docs/actor_dialog_development.md).
- `WorldEvents` publishes world facts. `NpcCognition` coordinates perception and decisions.
  Godot validates backend replies and owns world changes. Use `NpcSaveCoordinator` for
  writes. See [cognition ownership](docs/npc_cognition_architecture.md) and
  [town life](docs/town_life.md).
- Follow the existing runtime for development tools. The [dialog backend](tools/server/README.md)
  and [Godot MCP](tools/godot-mcp/README.md) have separate Node dependencies.

## Art direction and world building

- **Everything visible follows the game pixel grid.** The logical viewport is 240 × 160.
  One terrain tile is 8 × 8 game pixels. Use nearest sampling and whole game pixels for
  sprites, UI, shader edges, shadow projections, light falloff, particles and halos.
  At integer zoom, a firefly's glow and a tree's shadow must have the same pixel size as
  the sprites. Keep physics and camera interpolation independent of this rendering rule.
- Inspect the existing assets and the last approved in-game look before drawing. Reuse
  matching sprites, especially trees shared with the surrounding region. New pixel art
  is welcome when it matches the palette, scale, outlines, shading and detail density.
  When fixing a defect, preserve the detail the user liked. Compare the same view before
  and after, including neighboring assets outside the edited area.
- Ground settlements in real medieval examples. Let terrain, crossings, trades and
  household plots shape winding lanes, uneven frontages and clusters around shared places.
  Avoid square perimeters and uniform spacing. Group clutter where people work or travel.
  Keep paths, doors, sightlines and interaction points usable.
- Inspect terrain transitions, fence ends, corners and wall junctions at tile scale.
  Join vertical and horizontal walls without gaps or doubled posts. Check furniture
  pivots and draw order with an actor in front, behind and seated. Furnish rooms for the
  people who use them, with distinct tools, textiles and signs of daily life.
- Project shadows from the feet as the sun moves. Combine overlapping silhouettes before
  applying opacity once. Keep contact shading separate. Anchor trunks and move crowns
  coherently so leaves never tear into strips. Check both sprite orientations through
  a sway cycle. The tree must stay visible and its shadow must stay attached.
- Give light and motion a visible source. Clip daylight to windows and partitions, let
  candles and hearths flicker subtly at night, and keep ambient particles appropriate to
  the location, weather and hour. Check lighting on both sides of a door transition.

## NPCs and conversation

- **The whole game must work offline by default.** NPC decisions, routines, relationships,
  trade and dialogue must work without network calls, a server, keys or model files.
  Keep model assistance opt-in via `ARCADIA_AI=1`. Both modes share game rules and saves.
- Give residents reasons for their actions. Use needs, work, personal goals, relationships,
  past events and weather. Show activity through movement, poses and props. Base outcomes
  on what actually happened and gossip on what the speaker could know.
- Offer contextual player lines with explicit intents offline. Show free typing only when
  model chat is enabled and available. On a connection failure, restore choices without
  guessing the player's intent or recording a failed exchange. Test with zero network
  requests offline and simulate a provider disconnect mid-conversation.
- Make replies follow the previous line and the speaker's circumstances. Vary topics
  as well as wording. Remember delivered lines across saves and discourage neighbors
  from repeating one another. Test several turns, repeat visits and a save/reload.
- Match the [UI theme](assets/art/ui/theme.tres), including its pixel font, palette and
  frame details. Keep portraits, text and choices visually connected, with a clear
  selection and compact navigation. Check long replies and immediate follow-ups at
  240 × 160. Click the actual controls and test keyboard focus, paging both ways,
  selecting once per input and leaving the conversation.

## Godot MCP

Use the project `godot` server for engine queries or a requested debug run. Check
`get_godot_version` and `get_project_info` with the absolute checkout root as `projectPath`
before editing through MCP. Review the resulting diff. Stop only runs you started.
If tools are unavailable, follow the [connection check](tools/godot-mcp/README.md) and
continue with the Godot CLI. MCP discovery alone does not validate game changes.

## Validation

Run from the root. Set `GODOT` to the executable or use `godot` on PATH. On macOS
the standard path is `/Applications/Godot.app/Contents/MacOS/Godot`. Check
`"${GODOT:-godot}" --version`. On a fresh checkout, use
`"${GODOT:-godot}" --headless --path . --import` to populate imports and script classes.

| Change | Checks |
| --- | --- |
| Each changed GDScript | `"${GODOT:-godot}" --headless --path . --script res://path/to/file.gd --check-only` |
| Gameplay, UI, resources, scenes, input or autoloads | `./tools/run_godot_tests.sh` or `.\tools\run_godot_tests.ps1` |
| Scenes, resources, actors, input or autoloads | Also run `"${GODOT:-godot}" --headless --path . --quit-after 2` with isolated user data |
| Region layout, terrain or prop placement | Run `"${GODOT:-godot}" --headless --path . --script res://tools/world/check_region.gd` for routes and collisions |
| Region effects or camera | Run the relevant rendered test under `res://tests/integration/` with `--script` and **without** `--headless`. Use `region_effects_test.gd` for effects or `pixel_camera_test.gd` with `--fixed-fps 60` for camera changes |
| Cognition, NPC tasks, town life or server routes | Run `./tools/run_npc_cognition_checks.sh` or its PowerShell equivalent. This includes the unit suite |
| MCP or client configuration | `npm --prefix tools/godot-mcp test` and check discovery in the affected client |

For visual changes, inspect the running game with isolated saves. Reproduce the reported
view, check the wider composition and inspect native pixels at integer zoom. Watch motion
over time. For lighting, compare day and night. See [world verification](docs/world_region.md#verification)
for captures and 1×, 3× and 6× comparisons. Share a representative screenshot for visual
revisions. If rendering or local art is unavailable, state what remains unverified.

See [Godot testing](docs/godot_testing.md) for the direct runner, integration scripts,
filters and backend checks. Add regression coverage for behavior changes. Inspect output
for script errors even on exit 0. Report failed, skipped or unavailable checks separately.

## Branches, commits and delivery

1. Use a dedicated branch for non-trivial work. Never implement directly on `master`.
   Before branching from `master`, fetch `origin`, fast-forward local `master` and verify
   it matches `origin/master`. Preserve existing branch work and check the merge scope.
2. Use `feat/`, `fix/`, `refactor/`, `docs/` or `chore/` with a short lowercase kebab-case
   description and no tool prefix. Match the change type where possible.
3. Review the diff and stage only intended files. At the end of each completed turn with
   repository changes, commit and push the current feature branch unless blocked or the
   user requests otherwise, including an uncommitted checkpoint. Push elsewhere or force
   push only on explicit request.
4. Use Conventional Commits, e.g. `fix(dialog): preserve page breaks`. Allowed types are
   `feat`, `fix`, `refactor`, `perf`, `style`, `test`, `docs`, `build`, `ops` and `chore`.
   Use an optional descriptive scope without issue IDs and a lowercase imperative
   description without a final period. Breaking changes require `!` before the colon
   and a `BREAKING CHANGE:` footer. Keep default merge and revert messages.
5. For a requested PR or approval such as “ready”, “feature is ready”, “looks good” or
   “ship it”, review the entire branch against `origin/master`, correct issues, validate,
   commit and push, then open or update the branch's PR targeting `master`. Keep its
   description and validation current as the branch grows. Leave review and merge to
   the user unless explicitly asked to merge. When asked, verify the target, head and
   checks, merge through the PR and confirm the result on `origin/master`.
