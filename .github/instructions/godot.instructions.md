---
applyTo: "**/*.gd,**/*.tscn,**/*.scn,**/*.tres,**/*.res,**/*.gdshader,**/*.gdshaderinc,project.godot"
---

# Arcadia Godot files

Read [AGENTS.md](../../AGENTS.md) and the [Godot 4.7.1 skill](../skills/godot-gdscript/SKILL.md)
before working on these files. Use typed GDScript for gameplay and UI.

Inspect the owning scene, script and referenced resources together. Preserve actor child
paths, exported property names, resource UIDs and scene signal connections. Check the
Input Map and autoloads in `project.godot`. Keep state scripts behind actor methods.

Check each changed script, run the relevant suites and smoke-test affected scenes per
[the validation table](../../AGENTS.md#validation). Inspect scene and resource diffs
for unrelated editor rewrites.
