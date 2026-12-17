import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const widget = readFileSync(new URL('bar/widgets/Workspaces.qml', shell), 'utf8');
const base = readFileSync(new URL('Ui/BarWidget.qml', shell), 'utf8');
const button = readFileSync(new URL('Ui/WidgetButton.qml', shell), 'utf8');

function method(source, name, context = {}) {
  const match = source.match(new RegExp(`^  function ${name}\\([^\\n]*\\n[\\s\\S]*?^  }`, 'm'));
  assert.ok(match, `${name} is defined`);
  return vm.runInNewContext(`(${match[0].trim()})`, context);
}

test('the workspace indicator uses filled layout glyphs with a square fallback', () => {
  const glyph = method(widget, 'modeGlyph');
  for (const [mode, code] of Object.entries({ dwindle: 0xf14fb, scrolling: 0xf0765, master: 0xf0536, monocle: 0xf070b })) {
    assert.equal(glyph(mode).codePointAt(0), code, mode);
  }
  assert.equal(glyph('unknown'), glyph('dwindle'));
  assert.equal(glyph('floating'), glyph('dwindle'));
});

test('only the shown workspace uses reduced, optically centered icons in a fixed slot', () => {
  assert.match(widget, /^        opticalIcons: shown$/m);
  assert.match(widget, /^        opticalIconSize: Style\.bar\.iconSize \* 0\.8$/m);
  assert.match(button, /^  property real opticalIconSize: Style\.bar\.iconSize$/m);
  assert.match(button, /^        paintedSize: root\.opticalIconSize$/m);
  assert.match(widget, /^        fixedWidth: root\.vertical \? root\.barSize : Style\.space\(20\)$/m);
});

test('click cycles the shown workspace after focusing its monitor when needed', () => {
  const runs = [];
  const root = { bar: { run: command => runs.push(command) }, monitor: { focused: true }, monitorName: 'DP-1' };
  const cycle = method(widget, 'cycleLayout', { root, Util: { shellQuote: value => `'${value}'` } });
  cycle();
  root.monitor.focused = false;
  cycle();
  const helper = '/usr/share/mirroros/compositor/workspace-layout';
  assert.deepEqual(runs, [helper, `hyprctl dispatch 'hl.dsp.focus({ monitor = "DP-1" })' >/dev/null && ${helper}`]);
  assert.match(widget, /if \(shown\) root\.cycleLayout\(\)/);
});

test('neutral IPC broadcasts layout refresh to every bar and reload also refreshes', () => {
  const handler = widget.match(/IpcHandler\s*\{\s*target: "workspaces"\s*function refresh\(\): void \{ ([^{}]+) \}/);
  assert.ok(handler);
  assert.match(widget, /moduleName: "omarchy\.workspaces"/);
  const refreshed = [];
  const root = { bar: { moduleWidgets(name) {
    assert.equal(name, 'omarchy.workspaces');
    return [1, 2].map(id => ({ refresh: () => refreshed.push(id) }));
  } } };
  const context = { root, bar: root.bar, moduleName: 'omarchy.workspaces' };
  root.broadcast = method(base, 'broadcast', context);
  vm.runInNewContext(handler[1], context);
  assert.deepEqual(refreshed, [1, 2]);
  assert.match(widget, /if \(name === "configreloaded"\) root\.refresh\(\)/);
});
