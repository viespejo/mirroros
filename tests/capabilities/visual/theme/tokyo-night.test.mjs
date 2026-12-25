import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { test } from 'node:test';
import { generatePalettes } from '../../../../capabilities/visual/theme/gtk-sources/generate.mjs';
import { contrast } from '../../../../capabilities/visual/gtk4/icon-sources/generate.mjs';

const theme = new URL('../../../../capabilities/visual/theme/', import.meta.url);
const path = name => new URL(`tokyo-night/${name}`, theme);
const read = name => readFileSync(path(name), 'utf8');
const palette = read('colors.toml');
const roles = Object.fromEntries([...palette.matchAll(/^([a-z_]+) = "(#[a-f0-9]{6})"$/gm)]
  .map(([, role, hex]) => [role, hex]));
const rgb = role => [...roles[role].matchAll(/[\da-f]{2}/g)].map(([pair]) => parseInt(pair, 16));
const hex = role => roles[role].slice(1);

function settings(text) {
  return Object.fromEntries([...text.matchAll(/^([\w-]+)\s*=\s*(.+)$/gm)].map(([, key, value]) => [key, value]));
}

test('Tokyo Night has the full dark theme contract and retains the Omarchy notice', () => {
  assert.deepEqual(readdirSync(path('')).sort(), ['LICENSE.omarchy', 'backgrounds', 'btop.theme', 'chromium.theme', 'colors.toml',
    'foot.ini', 'gtk-3.0.css', 'gtk-4.0.css', 'heidisql.colors', 'hyprland.lua', 'hyprlock.conf', 'libadwaita.css',
    'neovim.lua', 'shell.toml', 'theme.name']);
  assert.match(palette, /Omarchy at 2ddeb691a/);
  assert.equal(settings(palette).mode, '"dark"');
  assert.equal(read('theme.name'), 'tokyo-night\n');
  assert.equal(read('LICENSE.omarchy'), readFileSync(new URL('default/LICENSE.omarchy', theme), 'utf8'));
  assert.equal(read('shell.toml'), readFileSync(new URL('default/shell.toml', theme), 'utf8'));
});

test('Foot, Hyprland, lock, Chromium and Neovim use the declared roles', () => {
  const foot = { background: hex('background'), foreground: hex('foreground'),
    'selection-background': hex('selection'), 'selection-foreground': hex('foreground'), urls: hex('cyan'),
    cursor: `${hex('background')} ${hex('foreground')}` };
  for (const [prefix, list] of Object.entries({
    regular: ['dark_background', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'foreground'],
    bright: ['muted', 'bright_red', 'bright_green', 'bright_yellow', 'bright_blue', 'bright_magenta', 'bright_cyan', 'bright_foreground'],
  })) list.forEach((role, index) => { foot[`${prefix}${index}`] = hex(role); });
  assert.match(read('foot.ini'), /^\[colors-dark\]$/m);
  assert.deepEqual(settings(read('foot.ini')), foot);

  const borders = [...read('hyprland.lua').matchAll(/^  (\w+_border) = "(rgba\([a-f0-9]{8}\))",$/gm)];
  assert.deepEqual(borders.map(([, key, value]) => [key, value]), [
    ['active_border', `rgba(${hex('accent')}ff)`], ['inactive_border', `rgba(${hex('muted')}aa)`],
  ]);
  const lock = Object.fromEntries([...read('hyprlock.conf').matchAll(/^\$(\w+) = (.+)$/gm)]
    .map(([, key, value]) => [key, value]));
  assert.deepEqual(lock, {
    background: `rgb(${rgb('background').join(', ')})`, field: `rgba(${rgb('background').join(', ')}, 0.8)`,
    foreground: `rgb(${rgb('foreground').join(', ')})`, accent: `rgb(${rgb('accent').join(', ')})`,
    failure: `rgb(${rgb('red').join(', ')})`,
  });
  assert.equal(read('chromium.theme'), `${rgb('background').join(',')}\n`);
  const cursor = rgb('background').map((base, index) => Math.round(base * 0.7 + rgb('lighter_background')[index] * 0.3)
    .toString(16).padStart(2, '0')).join('');
  assert.deepEqual([...read('neovim.lua').matchAll(/^  (\w+) = "(#[a-f0-9]{6})",$/gm)]
    .map(([, group, value]) => [group, value]), [
    ['Normal', roles.background], ['SignColumn', roles.background], ['CursorLine', `#${cursor}`], ['LineNr', roles.background],
  ]);
});

test('native GTK palettes are generator output and libadwaita follows the shared semantic roles', () => {
  for (const [file, css] of Object.entries(generatePalettes(palette))) assert.equal(read(file), css);
  const gtk = Object.fromEntries([...read('gtk-4.0.css').matchAll(/^@define-color mirroros_([a-z]+) (#[a-f0-9]{6});$/gm)]
    .map(([, role, value]) => [role, value]));
  const variables = file => [...file.matchAll(/^  --([a-z-]+): (#[a-f0-9]{6}); \/\* ([a-z]+) \*\/$/gm)];
  const expected = variables(readFileSync(new URL('default/libadwaita.css', theme), 'utf8'));
  assert.deepEqual(variables(read('libadwaita.css')).map(([, variable, value, role]) => [variable, value, role]),
    expected.map(([, variable, , role]) => [variable, gtk[role], role]));
});

test('HeidiSQL roles keep the 22-role layout and meet the contrast contract', () => {
  const active = ['foreground', 'selection', 'light_foreground', 'muted', 'darker_background', 'dark_background',
    'foreground', 'bright_foreground', 'foreground', 'dark_background', 'lighter_background', 'darker_background',
    'accent', 'darker_background', 'cyan', 'magenta', 'background', 'darker_background', 'lighter_background',
    'light_foreground', 'accent', 'accent'];
  const disabled = [...active];
  for (const index of [0, 6, 8, 19]) disabled[index] = 'dark_foreground';
  for (const index of [14, 15, 21]) disabled[index] = 'muted';
  disabled[1] = 'lighter_background';
  disabled[12] = 'selection';
  disabled[13] = 'foreground';
  const scheme = read('heidisql.colors');
  assert.match(scheme, /^\[ColorScheme\]\n/);
  assert.deepEqual(settings(scheme), Object.fromEntries(Object.entries({ active, disabled, inactive: active })
    .map(([group, list]) => [`${group}_colors`, list.map(role => roles[role]).join(', ')])));
  for (const [group, list] of Object.entries({ active, disabled, inactive: active })) {
    for (const [fg, bg, minimum] of [[20, 9, 3], [6, 9, 4.5], [0, 10, 4.5], [8, 1, 4.5], [13, 12, 4.5], [19, 18, 4.5]]) {
      const limit = group === 'disabled' && [0, 6, 8, 19].includes(fg) ? 3 : minimum;
      assert.ok(contrast(roles[list[fg]], roles[list[bg]]) + 0.05 >= limit, `${group} roles ${fg}/${bg}`);
    }
  }
});

test('the first background is the recorded MirrorOS symbol PNG', () => {
  const file = '1-mirroros-tokyo-night.png';
  const png = readFileSync(path(`backgrounds/${file}`));
  assert.equal(readdirSync(path('backgrounds'))[0], file);
  assert.equal(png.subarray(0, 8).toString('hex'), '89504e470d0a1a0a');
  assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20), png[24], png[25]], [2560, 1440, 16, 2]);
  const hash = createHash('sha256').update(png).digest('hex');
  const sources = readFileSync(new URL('sources.md', theme), 'utf8');
  assert.ok(sources.includes(`\`tokyo-night/backgrounds/${file}\` | \`${hash}\` | 2560×1440, 16-bit RGB | MirrorOS-composed`));
});
