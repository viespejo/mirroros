import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../../..');
const read = path => readFileSync(join(root, path), 'utf8');

test('Quickshell shared font requests the monospace alias', () => {
  const style = read('capabilities/desktop/shell/Commons/Style.qml');
  assert.match(style, /^  property string fontFamily: "monospace"$/m);
  assert.doesNotMatch(style, /PROVISIONAL/);
  assert.match(style, /^  property int fontBaseSize: 12$/m);
});

test('Hyprland group bar requests the monospace alias', () => {
  const defaults = read('capabilities/desktop/compositor/providers/hyprland/defaults.lua');
  assert.match(defaults, /^        groupbar = \{[^{}]*^            font_family = "monospace",$/m);
});

test('hyprlock shared font requests the monospace alias', () => {
  const lock = read('capabilities/desktop/lock/hyprlock.conf');
  assert.match(lock, /^\$font = monospace$/m);
  const families = [...lock.matchAll(/^\s*font_family\s*=\s*(.+)$/gm)].map(match => match[1]);
  assert.ok(families.length > 0);
  for (const family of families) assert.equal(family, '$font');
});

test('GTK retains the Strata-derived family stack', () => {
  for (const toolkit of ['gtk3', 'gtk4']) {
    const css = read(`capabilities/visual/${toolkit}/typography.css`);
    assert.match(css, /font-family: "JetBrains Mono", "JetBrainsMono Nerd Font", monospace;/, toolkit);
  }
});

test('foot retains the explicit Nerd Font Mono family and size', () => {
  for (const file of ['foot.ini', 'defaults.ini']) {
    const ini = read(`capabilities/desktop/terminal/${file}`);
    assert.match(ini, /^font=JetBrainsMono Nerd Font Mono:size=11$/m, file);
  }
});

test('the default interface font matches the shell text base', () => {
  assert.match(read('capabilities/desktop/portal/00-mirroros-appearance'), /^font-name='Adwaita Sans 9'$/m);
});

test('SDDM retains the explicit JetBrainsMono Nerd Font family', () => {
  const theme = read('capabilities/desktop/login/sddm/mirroros/theme.conf');
  assert.match(theme, /^font="JetBrainsMono Nerd Font"$/m);
});

test('notification toasts retain Liberation Sans', () => {
  const toast = read('capabilities/desktop/shell/notifications/Toast.qml');
  const families = [...toast.matchAll(/font\.family: "Liberation Sans"/g)];
  assert.equal(families.length, 3);
});
