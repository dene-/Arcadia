import { execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('../../', import.meta.url)));
const server = new URL('./node_modules/godot-mcp/build/index.js', import.meta.url);
if (!existsSync(server)) {
  console.error('Install Godot MCP first: npm ci --prefix tools/godot-mcp');
  process.exit(1);
}

// Match the project test wrappers and pass the same executable to the upstream server.
const macApp = '/Applications/Godot.app/Contents/MacOS/Godot';
const binary = process.env.GODOT || process.env.GODOT_PATH ||
  (process.platform === 'darwin' && existsSync(macApp) ? macApp : 'godot');
try {
  const version = execFileSync(binary, ['--version'], { encoding: 'utf8', timeout: 10000 }).trim();
  if (!/^4\.7\.1(?:\.|$)/.test(version)) {
    throw new Error(`expected 4.7.1, got ${version}`);
  }
} catch (error) {
  console.error(`Cannot use ${binary}: ${error.message}. Set GODOT to the 4.7.1 executable.`);
  process.exit(1);
}
process.env.GODOT_PATH = binary;
await import(server);
