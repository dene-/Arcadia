import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';

const projectPath = fileURLToPath(new URL('../../', import.meta.url));
const scratch = mkdtempSync(join(tmpdir(), 'arcadia mcp '));
const client = new Client({ name: 'arcadia-check', version: '1.0.0' });
const transport = new StdioClientTransport({
  command: process.execPath,
  args: ['tools/godot-mcp/start.mjs'],
  cwd: projectPath,
  env: {
    HOME: scratch,
    XDG_DATA_HOME: scratch,
    APPDATA: scratch,
    GODOT: process.env.GODOT || '',
    GODOT_PATH: process.env.GODOT_PATH || '',
  },
});

async function call(name, args = {}) {
  const result = await client.callTool({ name, arguments: args });
  const text = result.content.map(part => part.text).join('\n');
  assert.ok(!result.isError, text);
  return text;
}

try {
  await client.connect(transport);
  const { tools } = await client.listTools();
  for (const name of ['run_project', 'stop_project', 'get_debug_output']) {
    assert.ok(tools.some(tool => tool.name === name), `Missing ${name}`);
  }
  const version = await call('get_godot_version');
  assert.match(version, /^4\.7\.1\./);
  const info = JSON.parse(await call('get_project_info', { projectPath }));
  assert.equal(info.path, projectPath);
  assert.equal(info.godotVersion, version);
  // Exercise the server's bundled headless GDScript against a real, tracked sidecar.
  const filePath = 'game/actors/player/base_player.gd';
  const uid = readFileSync(join(projectPath, filePath + '.uid'), 'utf8').trim();
  const output = await call('get_uid', { projectPath, filePath });
  assert.ok(uid.startsWith('uid://') && output.includes(uid), output);

  // Verify scene edits and resource properties without writing into Arcadia.
  writeFileSync(join(scratch, 'project.godot'), 'config_version=5\n[application]\nconfig/name="Probe"\n');
  writeFileSync(join(scratch, 'shape.tres'), '[gd_resource type="CircleShape2D" format=3]\n[resource]\nradius = 8.0\n');
  const scene = { projectPath: scratch, scenePath: 'probe.tscn' };
  await call('create_scene', { ...scene, rootNodeType: 'Area2D' });
  await call('add_node', {
    ...scene, nodeType: 'CollisionShape2D', nodeName: 'HitShape',
    properties: { shape: 'res://shape.tres' },
  });
  const saved = readFileSync(join(scratch, scene.scenePath), 'utf8');
  assert.match(saved, /name="HitShape" type="CollisionShape2D"/);
  assert.match(saved, /path="res:\/\/shape.tres"/);
  assert.match(saved, /shape = ExtResource\(/);
  console.log(`Godot ${version} · ${tools.length} tools · ${projectPath} · ${uid}`);
} finally {
  await client.close();
  rmSync(scratch, { recursive: true, force: true });
}
