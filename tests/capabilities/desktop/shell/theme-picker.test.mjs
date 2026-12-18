import test from 'node:test';
import assert from 'node:assert/strict';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';

const shell = resolve('capabilities/desktop/shell');
const themes = resolve('capabilities/visual/theme');

test('theme refresh IPC re-resolves the palette and refreshes the wallpaper catalog', () => {
  const entry = readFileSync(join(shell, 'shell.qml'), 'utf8');
  const handler = entry.match(/IpcHandler \{\n    target: "theme"([\s\S]*?)\n  \}/)?.[1];
  assert.ok(handler, 'missing theme IPC handler');
  assert.match(handler, /function refresh\(\): string/);
  assert.match(handler, /Color\.refreshTheme\(\)/);
  assert.match(handler, /desktopShell\.wallpaperLibrary\.refresh\(desktopShell\.wallpaperPicker\.opened\)/);
});

test('Style → Theme and the theme open IPC reach the picker, which only launches theme-set', () => {
  const entry = readFileSync(join(shell, 'shell.qml'), 'utf8');
  const handler = entry.match(/IpcHandler \{\n    target: "theme"([\s\S]*?)\n  \}/)?.[1];
  assert.match(handler, /function open\(\): string \{\s+return desktopShell\.themePicker\.open\(\)/);
  assert.match(entry, /themePicker: desktopShell\.themePicker/);
  const menu = readFileSync(join(shell, 'menu/Menu.qml'), 'utf8');
  assert.match(menu, /command === "theme:open" && root\.themePicker\) \{\s+root\.themePicker\.open\(\)/);
  const picker = readFileSync(join(shell, 'ThemePicker.qml'), 'utf8');
  const selection = picker.match(/function applySelected\(\) \{([\s\S]*?)\n  \}/)?.[1];
  assert.match(selection, /switcher\.command = \["\/usr\/share\/mirroros\/themes\/theme-set", theme\.slug\]\s+switcher\.running = true$/m);
});

test('theme catalog prefers a preview, otherwise the first background, and keeps missing thumbnails selectable', (t) => {
  const root = mkdtempSync(join(tmpdir(), 'mirroros-theme-catalog-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const catalog = join(root, 'usr/share/mirroros/themes');
  mkdirSync(catalog, { recursive: true });
  cpSync(join(themes, 'check-trusted-path'), join(catalog, 'check-trusted-path'));
  for (const slug of ['default', 'tokyo-night', 'no-thumbnail', 'unpublished', 'UPPER']) {
    const dir = join(catalog, slug);
    mkdirSync(join(dir, 'backgrounds'), { recursive: true });
    if (slug !== 'unpublished') writeFileSync(join(dir, '.mirroros-manifest'), '');
    for (const file of ['2-second.png', '1-first.png']) writeFileSync(join(dir, 'backgrounds', file), '');
  }
  writeFileSync(join(catalog, 'tokyo-night/preview.webp'), '');
  symlinkSync(join(catalog, 'default'), join(catalog, 'linked-theme'));
  const cache = join(root, 'cache-stub');
  writeFileSync(cache, `[[ $1 != */no-thumbnail ]] || exit 0
shopt -s nullglob
for image in "$1"/*.webp "$2"/*.png; do printf '%s\\0%s\\0' "$image" "$image.thumb"; done
`);
  const picker = readFileSync(join(shell, 'ThemePicker.qml'), 'utf8');
  const lines = picker.match(/catalogScript: (\[[\s\S]*?\])\.join/)?.[1];
  const result = spawnSync('bash', ['-c', JSON.parse(lines).join('\n'), 'theme-catalog', root, String(process.getuid()), cache], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.stdout.split('\0'), [
    'default', join(catalog, 'default/backgrounds/1-first.png.thumb'),
    'no-thumbnail', '',
    'tokyo-night', join(catalog, 'tokyo-night/preview.webp.thumb'), '',
  ]);
});

const available = existsSync('/usr/bin/qs') && existsSync('/usr/bin/dbus-run-session') &&
  existsSync('/usr/lib/qt6/plugins/platforms/libqoffscreen.so');

test('the picker content loads offscreen with a stub for the Wayland overlay', { skip: !available }, (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'mirroros-theme-picker-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  mkdirSync(join(dir, 'qs'));
  cpSync(join(shell, 'Commons'), join(dir, 'qs/Commons'), { recursive: true });
  const picker = readFileSync(join(shell, 'ThemePicker.qml'), 'utf8')
    .replace('  PanelWindow {', '  Item {')
    .replace('    anchors { top: true; bottom: true; left: true; right: true }\n', '')
    .replace(/^    (screen|color|WlrLayershell\.\w+|exclusionMode): .*\n/gm, '');
  writeFileSync(join(dir, 'ThemePicker.qml'), picker);
  const runtime = join(dir, 'runtime');
  mkdirSync(runtime, { mode: 0o700 });
  const probe = join(dir, 'probe.qml');
  writeFileSync(probe, `import Quickshell
import QtQuick
ShellRoot {
  ThemePicker { id: picker }
  Timer {
    interval: 50
    running: true
    onTriggered: Qt.exit(picker.opened ? 1 : 0)
  }
}
`);
  const result = spawnSync('/usr/bin/dbus-run-session', ['--', '/usr/bin/qs', '-p', probe], {
    env: { ...process.env, QT_QPA_PLATFORM: 'offscreen', QML_IMPORT_PATH: dir, WAYLAND_DISPLAY: '',
      HOME: dir, XDG_RUNTIME_DIR: runtime, XDG_CONFIG_HOME: dir, XDG_STATE_HOME: dir, NO_COLOR: '1' },
    encoding: 'utf8', timeout: 5000,
  });
  const output = (result.stdout || '') + (result.stderr || '');
  assert.equal(result.status, 0, output || String(result.error));
  assert.doesNotMatch(output, /ThemePicker\.qml:/);
});

test('offscreen theme refresh reloads palette and surfaces and drops stale values on failure', { skip: !available }, (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'mirroros-theme-refresh-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const copy = join(dir, 'qs');
  const anchor = join(dir, 'root');
  const catalog = join(anchor, 'usr/share/mirroros/themes');
  const state = join(dir, 'state');
  const current = join(state, 'mirroros/current');
  const config = join(dir, 'config');
  const runtime = join(dir, 'runtime');
  cpSync(shell, copy, { recursive: true });
  mkdirSync(catalog, { recursive: true });
  mkdirSync(current, { recursive: true });
  mkdirSync(join(config, 'mirroros'), { recursive: true });
  mkdirSync(runtime, { mode: 0o700 });
  writeFileSync(join(config, 'mirroros/shell.toml'), '[menu]\ntext = "#123456"\n');
  for (const [slug, bar] of [['default', '#123abc'], ['tokyo-night', '#456def']]) {
    mkdirSync(join(catalog, slug));
    cpSync(join(themes, slug, 'colors.toml'), join(catalog, slug, 'colors.toml'));
    writeFileSync(join(catalog, slug, 'shell.toml'), `[bar]\ntext = "${bar}"\n`);
  }
  symlinkSync('/usr/share/mirroros/themes/default', join(current, 'theme'));
  symlinkSync('/usr/share/mirroros/themes/tokyo-night', join(current, 'next'));
  writeFileSync(join(dir, 'updated-shell.toml'), '[bar]\ntext = "#789abc"\n');
  const background = (slug) => readFileSync(join(catalog, slug, 'colors.toml'), 'utf8')
    .match(/^background\s*=\s*"(#[\da-f]{6})"/im)[1].toLowerCase();
  const qml = join(copy, 'Commons/Color.qml');
  let source = readFileSync(qml, 'utf8');
  for (const [from, to] of [
    ['"/usr/share/mirroros/themes/resolve-current", "/", root.stateHome, "0"',
      `${JSON.stringify(join(themes, 'resolve-current'))}, ${JSON.stringify(anchor)}, root.stateHome, "${process.getuid()}"`],
    ['var samePath = root.palettePath === lines[0] +', `var samePath = root.palettePath === ${JSON.stringify(anchor)} + lines[0] +`],
    ['root.palettePath = lines[0] +', `root.palettePath = ${JSON.stringify(anchor)} + lines[0] +`],
  ]) {
    assert.ok(source.includes(from), `missing probe substitution: ${from}`);
    source = source.replace(from, to);
  }
  writeFileSync(qml, source);
  const probe = join(dir, 'probe.qml');
  writeFileSync(probe, `import Quickshell
import Quickshell.Io
import QtQuick
import qs.Commons as Commons
ShellRoot {
  id: root
  property int phase: 0
  Process {
    id: changeLink
    onExited: function(code) {
      if (code !== 0 || !Commons.Color.refreshTheme()) Qt.exit(1)
    }
  }
  Timer {
    interval: 20
    running: true
    repeat: true
    onTriggered: {
      const color = Commons.Color
      if (root.phase === 0 && String(color.background) === ${JSON.stringify(background('default'))} && String(color.bar.text) === "#123abc") {
        root.phase = 1
        changeLink.command = ${JSON.stringify(['mv', '-T', join(current, 'next'), join(current, 'theme')])}
        changeLink.running = true
      } else if (root.phase === 1 && String(color.background) === ${JSON.stringify(background('tokyo-night'))} && String(color.bar.text) === "#456def") {
        if (String(color.menu.text) !== "#123456") { Qt.exit(1); return }
        root.phase = 2
        changeLink.command = ${JSON.stringify(['mv', '-T', join(dir, 'updated-shell.toml'), join(catalog, 'tokyo-night/shell.toml')])}
        changeLink.running = true
      } else if (root.phase === 2 && String(color.bar.text) === "#789abc") {
        root.phase = 3
        changeLink.command = ${JSON.stringify(['rm', join(catalog, 'default/colors.toml'), join(catalog, 'tokyo-night/colors.toml')])}
        changeLink.running = true
      } else if (root.phase === 3 && String(color.background) === "#101315" && String(color.bar.text) === "#cacccc") {
        console.log("REFRESH COMPLETE " + color.menu.text)
        Qt.quit()
      }
    }
  }
  Timer { interval: 5000; running: true; onTriggered: { console.error("Refresh timed out at phase " + root.phase); Qt.exit(1) } }
}
`);
  const result = spawnSync('/usr/bin/dbus-run-session', ['--', '/usr/bin/qs', '-p', probe], {
    env: { ...process.env, QT_QPA_PLATFORM: 'offscreen', QML_IMPORT_PATH: dir,
      WAYLAND_DISPLAY: '', XDG_RUNTIME_DIR: runtime, XDG_STATE_HOME: state, XDG_CONFIG_HOME: config, NO_COLOR: '1' },
    encoding: 'utf8', timeout: 8000,
  });
  const output = (result.stdout || '') + (result.stderr || '');
  assert.equal(result.status, 0, output || String(result.error));
  assert.match(output, /REFRESH COMPLETE #123456/);
});
