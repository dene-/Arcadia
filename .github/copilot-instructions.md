# Arcadia

Follow the [project guide](../AGENTS.md) for architecture, validation, branches, commits
and delivery. Before any Godot work, read the [local skill](skills/godot-gdscript/SKILL.md)
even if automatic skill discovery is unavailable.

Target Godot 4.7.1 and typed GDScript for gameplay, UI and engine tests. Preserve the
existing Node tooling and use mock providers. Keep credentials, player saves and licensed
world packs out of commits.

The workspace `godot` MCP server uses [this setup and connection check](../tools/godot-mcp/README.md).
Run the applicable checks in [AGENTS.md](../AGENTS.md#validation) even when MCP works.
Report the checks run and any gaps.
