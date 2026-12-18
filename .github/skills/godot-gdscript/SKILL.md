---
name: godot-gdscript
description: Use for planning, implementing, debugging, reviewing, documenting or validating Arcadia’s Godot 4.7.1 scripts, scenes, resources, UI, project settings and tests.
---

# Godot development in Arcadia

Use [AGENTS.md](../../../AGENTS.md) for ownership, required checks and delivery.
Write gameplay, UI and engine tests in typed GDScript. Use the existing formats for
scenes, resources, configuration, shaders, documentation and development tools.

## Trace the change

1. Find the owning scene and script. Check inherited scenes, exported resources, signal
   connections and callers. Confirm the node paths, autoloads and actions in this checkout.
2. For a bug, reproduce the smallest failing case. Check when nodes become ready, who
   owns mutable state, and whether a second signal connection or state transition
   duplicates the action. Add a regression test when practical.
3. Use the [actor guide](../../../docs/actor_dialog_development.md) for combat or dialog,
   [cognition ownership](../../../docs/npc_cognition_architecture.md) for NPC decisions,
   and [world layout](../../../docs/world_region.md) for generated terrain.
4. For engine-assisted inspection, use the [Godot MCP guide](../../../tools/godot-mcp/README.md).
   Prefer a targeted text patch for small changes to existing scenes and resources.
   Keep generated caches and unrelated editor resaves out of the diff.

## Write code that fits the project

- Use tabs and follow the surrounding script. Prefer lines under 100 characters.
  Use `snake_case` for files, variables, functions, signals, groups and actions,
  `PascalCase` for classes and nodes, `CONSTANT_CASE` for constants and enum members,
  and a leading underscore for private members.
- Put annotations, `class_name` and `extends` first. Group signals, enums, constants,
  exports, fields and `@onready` references before lifecycle methods, public methods,
  helpers and callbacks. Document reusable APIs and non-obvious Inspector constraints
  with `##`.
- Type parameters, return values, signal payloads, callbacks and fields. Use `:=` for
  unambiguous types, typed collections where practical and helpers such as `minf` and
  `maxi`. Validate untyped JSON and dynamic resource loads at their boundary.
- Cache stable scene children with typed `@onready` references. Fail clearly for missing
  required setup. Reserve optional lookups for genuinely optional nodes. Check object
  lifetime after `await` if a scene or owner can disappear.
- Put movement and collision work in `_physics_process`. Use `_process` for frame-driven
  visuals and `_unhandled_input` for actions the UI can consume first. Respect dialog
  locks. Read actions through the actor's existing input helpers.
- Connect typed signals with Godot 4 callable syntax. Prevent duplicates on rebind and
  disconnect long-lived sources when needed. Let UI request actions and render changes.
  At the 240 × 160 logical viewport, verify clipping, focus and camera-independent HUD
  placement in a rendered run when changing layout.
- Use `Resource` for editable tuning and `RefCounted` for lightweight data. Check whether
  a resource is shared before mutating it. Preserve stable save keys and migration
  coverage. Avoid adding global state or polling in hot paths without evidence.

## Validate and report

Run the [checks for the changed files](../../../AGENTS.md#validation). See
[testing](../../../docs/godot_testing.md) for unit fixtures and standalone integrations.
For reviews, apply the [review checklist](references/gdscript_review_checklist.md).
Explain the observed behavior, changed contracts, validation and any remaining uncertainty.

The isolated examples demonstrate [top-down input](examples/player_controller_2d.gd),
[typed signals](examples/health_component.gd), [tuning](examples/character_stats.gd)
and [scene changes](examples/scene_loader_autoload.gd). Extend the existing game owners
when implementing these behaviors in Arcadia.
