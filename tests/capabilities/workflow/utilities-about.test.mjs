import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const root = new URL('../../../', import.meta.url);
const utilities = new URL('capabilities/workflow/utilities/', root);
const read = (file, base = utilities) => readFileSync(new URL(file, base), 'utf8');

test('About logo is the shared MirrorOS symbol scaled three times in each dimension', () => {
  const symbol = read('install/confirmation/symbol.txt', root).trimEnd().split('\n');
  const expected = symbol.flatMap((row) => Array(3).fill([...row].map((cell) => cell.repeat(3)).join('')));
  const logo = read('about-logo.txt');
  assert.equal(logo, `${expected.join('\n')}\n`);
  assert.equal(expected.length, 24);
  assert.equal(Math.max(...expected.map((row) => [...row].length)), 48);
});

test('About uses a dedicated strict JSON configuration with MirrorOS data', () => {
  const text = read('about.jsonc');
  const { logo, modules } = JSON.parse(text);
  assert.doesNotMatch(text, /omarchy/i);
  assert.equal(logo.source, '/usr/share/mirroros/utilities/about-logo.txt');
  assert.notEqual(modules[0], 'break');
  assert.notEqual(modules.at(-1), 'break');
  assert.equal(modules.find(({ key }) => key === '│ OS').text, 'echo MirrorOS');
  assert.deepEqual(modules.filter(({ type }) => type === 'cpu').map(({ format }) => format),
    ['{name}', '{cores-logical} threads']);
  assert.ok(modules.some(({ type }) => type === 'uptime'));
  for (const { format } of modules.filter(({ type }) => type === 'custom')) {
    assert.equal([...format.replace(/^\x1b\[90m/, '')].length, 54);
  }
});

test('About menu launches Foot with the app id matched by the centered Hyprland rule', () => {
  const menu = read('capabilities/desktop/shell/menu/Menu.qml', root);
  const defaults = read('capabilities/desktop/compositor/providers/hyprland/defaults.lua', root);
  const launch = menu.match(/command === "about:open"\) \{\s*Quickshell\.execDetached\(\["uwsm", "app", "--", "foot", "--app-id=([^"]+)", "-e", "\/usr\/share\/mirroros\/utilities\/about"\]\)/);
  const rule = defaults.match(/hl\.window_rule\(\{\s*name = "mirroros-about",\s*match = \{ class = "\^([^"]+)\$" \},\s*float = true,\s*center = true,\s*(?:--[^\n]*\s*)?size = \{ "min\(1222, monitor_w-48\)", "min\(684, monitor_h-74\)" \},\s*\}\)/);
  assert.equal(launch?.[1], 'mirroros-about');
  assert.equal(rule?.[1], launch[1]);
});
