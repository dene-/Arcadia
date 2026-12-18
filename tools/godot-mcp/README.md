# Godot MCP for Arcadia

The project runs [Coding-Solo’s Godot MCP](https://github.com/Coding-Solo/godot-mcp)
over stdio. It launches Godot processes and works on files on disk. It needs no editor
plugin, listening port, API key or running dialog backend. Save pending editor changes
before asking an agent to edit the same scene.

## Install and verify

Use Node.js 22 or newer, npm, Git and Godot 4.7.1. From the repository root run

```sh
npm ci --prefix tools/godot-mcp
npm --prefix tools/godot-mcp test
```

The install builds the pinned source with the local TypeScript compiler. Include dev
dependencies and allow the package's `prepare` script. Repeat after changing the lockfile
or creating a new checkout. Server startup uses the installed build and requires no network.

The launcher checks `GODOT`, then `GODOT_PATH`, then the standard macOS app bundle
(if present), then `godot` on PATH. An explicit setting must name the executable.
Set it in the environment that starts your client. For example on macOS use
`export GODOT="/Applications/Godot.app/Contents/MacOS/Godot"`. In PowerShell use
`$env:GODOT = "C:\Path\To\Godot_v4.7.1-stable_win64.exe"`.

The test opens a real MCP session, lists tools, checks the engine and project, and reads
the UID of `base_player.gd`. It also creates a disposable Godot project, adds a collision
shape from a resource and verifies the saved scene. It leaves Arcadia's scenes untouched.

## Connect a client

- **Codex** uses [project configuration](../../.codex/config.toml) in this trusted
  repository. From the checkout, run `codex mcp get godot` to check registration.
  In a new project session, call `get_godot_version` and `get_project_info` to confirm
  the connection. See [Codex MCP configuration](https://developers.openai.com/codex/mcp/).
- **VS Code with Copilot** uses [workspace settings](../../.vscode/mcp.json). Open
  the repository root, review the server command, and start `godot` from **MCP: List Servers**.
  See [VS Code MCP configuration](https://code.visualstudio.com/docs/copilot/reference/mcp-configuration).
- **Other stdio clients** can launch `node` with the absolute path to
  `tools/godot-mcp/start.mjs` as one argument. Use the same checkout as the editor.

Pass the absolute directory containing `project.godot` as `projectPath`. Use project-relative
paths such as `game/actors/player/base_player.gd` for `get_uid` and `game/world/scenes/world.tscn`
for scene files. The UID tool reads a separate `.uid` file. Scene UIDs may instead be
embedded in the scene header. Resource properties in `add_node` use `res://` paths.

For interactive testing, use `run_project`, `get_debug_output` and `stop_project` in the
same session. Capture output before the process exits. A normal run can write player
saves. Use the [isolated tests](../../docs/godot_testing.md) for automation. Review diffs
after scene writes. Avoid project-wide UID rewrites unless specifically requested.

## Troubleshooting and updates

- If no tools appear, check that the client can find Node and Git, rerun the install
  and test, then reconnect the server. Check for an older user-level registration with
  the same name. The server provides tools only. Codex may log “Method not found”
  for resource and resource-template lists. Confirm tool calls work separately.
- If startup fails, run `node tools/godot-mcp/start.mjs` from the root to read stderr.
  A healthy process waits on stdin until interrupted. Keep stdout reserved for MCP.
- The [pinned commit](https://github.com/Coding-Solo/godot-mcp/commit/1209744fad78f3998f98c7394fd0f6ef50da5281)
  includes node type validation and resource property loading beyond npm 0.1.1.
  The SDK override replaces the older upstream dependency. To update, review the
  upstream changes, pin the full revision in `package.json`, run
  `npm install --prefix tools/godot-mcp`, review the lockfile and run
  `npm audit --prefix tools/godot-mcp`. Repeat the clean install, test and client
  checks above before committing.
