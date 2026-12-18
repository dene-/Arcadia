# Arcadia

Godot 4.7.1 project for a top-down pixel RPG prototype with actor state machines, NPC dialog, enemies, drops, inventory, and HUD UI.

## Run And Validate

Open the project with Godot 4.7.1. The main scene is

```text
res://game/world/scenes/world.tscn
```

Set `GODOT` to the Godot 4.7.1 executable when `godot` is not already on `PATH`.

```powershell
$env:GODOT = "C:\Path\To\Godot_v4.7.1-stable_win64.exe"
.\tools\run_godot_tests.ps1
```

```bash
export GODOT="/path/to/godot"
./tools/run_godot_tests.sh
```

The test wrapper scripts can be run from the project root or from inside `tools/`.

Run script checks for changed `.gd` files and a short smoke test after scene, resource, actor, input, or autoload changes:

```bash
"${GODOT:-godot}" --headless --path . --script res://path/to/script.gd --check-only
"${GODOT:-godot}" --headless --path . --quit-after 2
```

See [Godot testing](docs/godot_testing.md) for test authoring and validation.

## Sound

Press **F4** to adjust the music, ambience, weather, footsteps, combat, voices,
world effects and interface volume. **Esc** closes the mixer and saves the levels.
See [audio generation and tests](tools/audio/README.md).

## Talking to residents

The town runs offline by default. Press **E** near a resident. Click a reply or select
one with **Up/Down** and confirm with **E** or **Enter**. Use **Left/Right** or **More**
to browse topics. **Goodbye** asks the resident to part ways and **Esc** closes immediately.

For optional model-assisted decisions and free typing, start the [dialog server](tools/server/README.md)
and launch Godot with the environment variable `ARCADIA_AI=1`. Leave it unset for local
play. If the server becomes unavailable, conversation switches back to choices.
See [town life](docs/town_life.md) for relationships, daily work, seasons and saves.

## AI development tools

Read [AGENTS.md](AGENTS.md) for the shared Codex and Copilot workflow.
To enable [Godot MCP](tools/godot-mcp/README.md) in a new checkout, run
`npm ci --prefix tools/godot-mcp` and `npm --prefix tools/godot-mcp test`.

## Folder Map

- `game/`: game-authored scenes, scripts, and gameplay resources.
- `assets/`: imported raw art and audio assets.
- `addons/`: Godot editor/runtime addons.
- `docs/`: long-form development notes.
- `tests/`: validation and test scripts.
- `tools/`: non-exported development tools, including the local dialog server.
- `AGENTS.md`: agent-facing architecture and validation rules.
