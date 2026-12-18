# Actor And Dialog Development Guide

This guide describes the current actor and dialog architecture for developers and AI agents. The goal is to make new features fit the existing project without turning `BasePlayer`, `BaseNpc`, or `DialogManager` into broad managers.

## Core Structure

`BaseActor` is the shared root for actor scenes that use combat areas, animation, and a state machine.

Shared actor scene contract:

- Root node extends `BaseActor` through a child class such as `BasePlayer` or `BaseNpc`.
- Required children:
  - `CollisionShape2D` (physical feet, separate from combat areas)
  - `AnimatedSprite2D`
  - `HitBox`
  - `HitBox/CollisionShape2D`
  - `HurtBox`
  - `StateMachine`
- Optional NPC-only children:
  - `InteractionArea`
  - `BloodParticles`

`BaseActor` owns:

- `state_changed`, `attack_connected`, `hurtbox_triggered`, and `died` signals
- `facing` and `health`
- shared sprite frame setup
- hitbox and hurtbox collision layer setup
- hitbox metadata (`owner`, `damage`)
- animation playback and sprite flipping
- common hitbox/hurtbox signal handling
- hit flash and `is_invulnerable()`, the shared hooks for hit feedback; a hit during invulnerability is neither consumed nor applied
- rounded body setup, navigation registration cleanup and wall-aware single-hit melee contact

`BasePlayer` owns:

- player data setup
- movement input reads
- attack press buffering (a press starts the swing at once; holding past the swing starts a charge), hurt stun, post-hit invulnerability with sprite blink, player knockback and slow out-of-combat health recovery
- player-specific speed helpers
- dialog lock behavior

`BaseNpc` owns:

- NPC data setup
- patrol and roam decisions
- interaction prompt behavior
- dialog backend profile methods
- hurt knockback and blood particles
- NPC-specific animation fallback from `run` to `walk`

## Adding A New NPC

Use data and resources before adding new code.

1. Create or duplicate an `NpcProfile` resource under `game/resources/actors/humans/`.
2. Create or duplicate an `NpcData` resource under `game/resources/actors/humans/`.
3. Assign:
   - `profile`
   - `sprite_frames`
   - `combat_layers`
   - movement, combat, interaction, and dialog flags
4. Instance `game/actors/npcs/base_npc.tscn` in the world.
5. Assign the new `NpcData` resource on the instance.

Add a new NPC script only when the NPC needs behavior that cannot be expressed through `NpcData`, state scripts, or existing resources.

Good extension points:

- Add new NPC states under `game/actors/npcs/states/` when behavior is stateful.
- Add fields to `NpcData` when the feature is tunable per NPC.
- Override methods in a derived NPC scene only for behavior unique to that NPC type.

Avoid:

- Hard-coding NPC names or jobs inside `BaseNpc`.
- Adding one-off behavior branches to `BaseNpc` for a single NPC.
- Having state scripts read `npc_data` directly unless the value is truly state-specific and no narrow NPC method exists yet.

## Player attacks and melee contact

Click to strike toward the cursor. An attack action without a pointer uses the current movement direction or the last heading. Each swing commits its own aim. Press again in the final 0.2 seconds to queue a follow-up. Holding past a normal attack builds a charge. Release early to cancel the build. Release after the gold cross appears for a wider slash with double damage and stronger knockback.

`BasePlayer` reads input, remembers aim, applies the tuned step and owns the damage override. Normal and charged states share the physics clock in `player/states/attack.gd`. With default tuning a normal swing takes 0.30 seconds, charge buildup takes another 0.44 seconds and release takes 0.40 seconds. `BaseActor.play_timed_animation` fits each clip to its state. Rendering and animation completion do not decide when a hit lands.

`BaseActor` duplicates the rectangular weapon shape per instance. It samples that shape against hurt areas during the active part of the cut. The target must be in front of the attacker, alive, vulnerable, in the same space and reachable without crossing a wall. A new swing can hit an opponent already overlapping the blade. `attack_connected` fires once per accepting target per swing. The ordinary area-entered signal still handles environmental hits.

## Enemy pursuit and positioning

Monsters can attack from any bearing. `NpcPursuit` uses `ActorRoute` and leases up to two simultaneous approaches to a target. Extra attackers wait nearby. Town guards retain their lateral approach and enforcement target restriction. Physical spacing comes from `ActorFootprint` and `ActorCrowd`. World geometry is layer 1 and moving bodies use layer 2.

A monster locks its aim during windup. A visible warning gives the player a chance to sidestep or interrupt. The active phase can move the attacker forward. Wolves and bats break away during recovery. Heavy monsters stay committed longer. Tune the timing, step, reach, search and return distance on the individual enemy's `NpcData`. Monsters cannot hit pack mates. After losing sight they investigate the last visible point briefly and return to their spawn area when far from home.

Run `tests/integration/combat_contact_test.gd`, `npc_combat_position_test.gd`, `actor_navigation_test.gd` and `actor_contacts_test.gd` headlessly at 30, 60 and 120 physics ticks using matching `--fixed-fps` and `-- <tick rate>` where supported. The combat fixture checks directional and mouse attacks, charging, recovery, continuous overlap, pack safety, sight loss, pursuit limits, all eight species, moving targets and walls.

## Adding Player Types Or Races

For player variants such as race, class, or character differences, prefer data and inherited scenes.

Recommended path:

1. Create a new `PlayerData` resource or a derived resource if new exported fields are needed.
2. Assign different:
   - `sprite_frames`
   - movement speeds
   - attack damage
   - charged attack damage, attack buffer, hurt stun, invulnerability, knockback and health recovery
   - combat layers
3. Use an inherited `base_player.tscn` scene when the variant needs different child nodes or visuals.
4. Add narrow methods to `BasePlayer` for state scripts to call.

Examples of narrow player methods:

- `current_move_speed()`
- `current_walk_animation_speed()`
- `is_jump_just_pressed()`
- `set_charged_attack_damage()`

If a feature only changes numbers, put it in `PlayerData`. If it changes scene composition, use an inherited scene. If it changes behavior across states, add a small method to `BasePlayer` and keep state scripts decoupled from the data resource.

Avoid:

- Reading `player_data` directly from state scripts.
- Creating separate player state scripts for every race unless the behavior truly differs.
- Adding runtime `InputMap` setup to actor scripts.

## Adding Actor Combat Features

Use `BaseActor` for shared combat-area mechanics only.

Add to `BaseActor` when all actor types should share the behavior:

- hitbox metadata conventions
- hurtbox filtering
- animation playback mechanics
- collision layer setup

Keep in `BasePlayer` or `BaseNpc` when behavior differs:

- player damage overrides
- NPC hurt knockback
- death transition timing
- blood particle visuals

For new damage rules, prefer adding a focused method or resource rather than broad conditionals. For example, a future `DamagePolicy` resource can be assigned from actor data if damage calculation becomes more complex.

## Input Actions

Player input actions are configured in `project.godot` under `[input]`.

Current actions:

- `player_left`
- `player_right`
- `player_up`
- `player_down`
- `player_attack`
- `player_interact`
- `player_jump`
- `player_run`

Scripts may read actions, but they should not create, remove, or mutate `InputMap` actions at runtime.

When adding a new input:

1. Add it in Project Settings > Input Map, or edit `project.godot`.
2. Add a named constant or narrow method on the owning actor script.
3. Have states call the owning actor method.

## Dialog Architecture

`DialogManager` is an Autoload scene at `/root/DialogManager`.

It owns dialog session flow:

- opening and closing dialog
- binding the current scene UI nodes
- requesting backend/fallback dialog text
- paginating text
- typewriter reveal
- voice character ticks
- offline reply choices, or free chat input for an enabled, responding model

Helper classes:

- `NpcReplyMenu` lays out contextual replies and forwards the selected intent and line.
- `NpcLocalDialogue` builds choices and responses from the speaker’s circumstances and recent lines.
- `NpcConversation` constructs context, requests one exchange through `NpcDecisionService` and commits valid, current responses.
- `NpcCognition`: shared cognition service, independent of dialogue presentation
- `NpcDecisionService`: the only scheduler of backend cognition and dialogue requests
- `NpcEventProcessor`: bounded background assessment and separate speech generation
- `WorldEvents` / `NpcPerceptionRouter`: world facts and extensible perception adapters
- `NpcWorldSave` / `NpcSaveCoordinator`: atomic world, mind and memory persistence and when it is written
- `NpcPerception`: sight, hearing and self-injury evidence for NPC observers
- `NpcMemoryStore`: save-owned memory, recent dialogue and observed events (relationships, knowledge and commitments live in each resident's `NpcMindState`)
- `NpcMemoryRetriever`: relevant memory selection and filtered recall
- `DialogBackendClient`: HTTP request and response parsing
- `DialogPaginator`: text pagination
- `DialogTypewriter`: text reveal timing
- `DialogVoicePlayer`: generated voice ticks

Dialog source contract:

- `get_npc_profile() -> NpcProfile`
- `get_cognitive_context() -> Dictionary`
- `get_backend_profile() -> Dictionary` (identity/knowledge only)
- `get_dialog_text() -> String`
- `is_able_to_chat() -> bool`

`BaseNpc` implements this contract from `NpcData` and `NpcProfile`.

See [NPC memory](npc_memory.md) for memory authoring, belief boundaries and persistence.
See [NPC perception](npc_perception.md) for combat observations, relationship effects and speech bubbles.
See [NPC cognition architecture](npc_cognition_architecture.md) for who owns what, the v2 routes, saves and the recipes for adding a goal or inspecting a stuck resident.

When adding dialog features:

- Add backend request/parse behavior to `DialogBackendClient`.
- Add pagination behavior to `DialogPaginator`.
- Add reveal behavior to `DialogTypewriter`.
- Add sound behavior to `DialogVoicePlayer`.
- Keep `DialogManager` focused on orchestration and UI state.

Avoid:

- Adding backend parsing directly to `DialogManager`.
- Having NPC state scripts know about dialog UI nodes.
- Adding broad dictionary payloads where a typed method or resource would be clearer.

## Sprite Animation Resources

Use `ActorSpriteFrames` and `ActorAnimationClip` for both player and NPC animations.

`ActorSpriteFrames` exports:

- `frame_size`
- `clips: Array[ActorAnimationClip]`

Each `ActorAnimationClip` defines:

- animation name
- sprite path
- frame duration
- source row and column range
- whether the source art faces right
- `up_source_row`: the sheet row seen from behind, published as `<name>_up`
- loop setting

Minifantasy and True Heroes character sheets hold four rows: two down views (the pack's left and right) and two up views. Clips read the left-facing down row and `BaseActor` mirrors it for the other side; set `up_source_row` to the matching up row and `BaseActor.facing_up` (set by `set_vertical_facing()` while moving up the screen) selects the `_up` variant, keeping the walk frame in step. True Heroes sheets list their right-facing row second, so `TownResidentArt` reads row 0 for guards.

A `die` clip needs a lying pose that `NpcRemains.fallen_frame()` can find: a frame clearly wider than tall that precedes any dissolve or effect burst. Residents without attack art lean through their walk frames as `attack`.

Do not add player-specific or NPC-specific SpriteFrames builder scripts unless their building logic actually differs.

## Validation Checklist

After actor, NPC, player, input, resource, or dialog changes:

1. Run `--check-only` for changed scripts.
2. Run `--headless --path . --quit-after 2`.
3. For resource changes, open or load scenes that reference those resources.
4. Search for stale script paths after deleting or renaming scripts.

Common searches:

```powershell
Get-ChildItem -Recurse -File -Include *.gd,*.tres,*.tscn | Select-String -Pattern 'OldClassName|old_script.gd'
Get-ChildItem -Recurse -File -Include *.gd | Select-String -Pattern 'InputMap|player_data|npc_data'
```
