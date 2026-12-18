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
| Cognition, NPC tasks, town life or server routes | Run `./tools/run_npc_cognition_checks.sh` or its PowerShell equivalent. This includes the unit suite |
| MCP or client configuration | `npm --prefix tools/godot-mcp test` and check discovery in the affected client |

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
   commit and push, then open a concise PR targeting `master`. Leave review and merge
   to the user unless explicitly asked to merge.
