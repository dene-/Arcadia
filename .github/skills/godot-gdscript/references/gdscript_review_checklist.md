# Arcadia GDScript review

Prioritize concrete regressions. For each finding, identify the file and line, triggering
condition, player-visible effect or broken contract, and a way to verify the fix.

- Does the script parse in Godot 4.7.1 with typed parameters, returns, signals and fields?
  Are dynamic values checked before conversion?
- Are paths relative to the correct owner, including inherited scenes? Are connections,
  UIDs, collision masks, Inspector values and resource sharing preserved?
- Do state scripts use actor methods? Can a transition, callback or late response run
  twice, operate on a freed node or override a newer decision?
- Do input actions exist in `project.godot`? Do UI focus and dialog locks suppress the
  right actions? Are movement and collision updates aligned with physics ticks?
- Can the UI fit 240 × 160 with long text? Does it update from gameplay events?
- For NPC changes, do perception, decisions, tasks and saves retain their
  [documented owners](../../../../docs/npc_cognition_architecture.md)? Are providers mocked
  and player saves isolated in tests?
- Are frequent allocations, loads and tree lookups justified in frame callbacks?
- Which [required checks](../../../../AGENTS.md#validation) ran? Distinguish a skipped
  integration, headless run or untested rendering path from a verified result.
