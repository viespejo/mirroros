import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { test } from 'node:test';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../../..');
const theme = resolve(root, 'capabilities/visual/theme');

test('the reviewed palette has unique valid values and the approved jade roles', () => {
  const text = readFileSync(resolve(theme, 'default/colors.toml'), 'utf8');
  const values = new Map();
  for (const line of text.split('\n')) {
    if (!line.trim() || line.trimStart().startsWith('#')) continue;
    const match = /^([a-z_]+) = "([^\"]+)"$/.exec(line);
    assert.ok(match, `unexpected palette line: ${line}`);
    assert.equal(values.has(match[1]), false, `duplicate key: ${match[1]}`);
    assert.ok(match[1] === 'mode' ? match[2] === 'dark' : /^#[0-9a-fA-F]{6}$/.test(match[2]));
    values.set(match[1], match[2]);
  }
  assert.equal(values.get('background'), '#111c18');
  assert.equal(values.get('foreground'), '#C1C497');
  assert.equal(values.get('accent'), '#509475');
  assert.equal(values.get('muted'), '#53685B');
  assert.equal(values.get('red'), '#FF5345');
});

test('the lock colors match the palette roles (ADR 0021)', () => {
  const palette = new Map();
  for (const match of readFileSync(resolve(theme, 'default/colors.toml'), 'utf8').matchAll(/^([a-z_]+) = "#([0-9a-fA-F]{6})"$/gm))
    palette.set(match[1], match[2].match(/../g).map(pair => parseInt(pair, 16)));
  const lock = new Map();
  for (const line of readFileSync(resolve(theme, 'default/hyprlock.conf'), 'utf8').split('\n')) {
    if (!line || line.startsWith('#')) continue;
    const match = /^\$([a-z_]+) = rgba?\(([0-9., ]+)\)$/.exec(line);
    assert.ok(match, `unexpected lock line: ${line}`);
    lock.set(match[1], match[2].split(',').map(Number));
  }
  assert.deepEqual([...lock.keys()].sort(), ['accent', 'background', 'failure', 'field', 'foreground']);
  assert.deepEqual(lock.get('background'), palette.get('background'));
  assert.deepEqual(lock.get('field'), [...palette.get('background'), 0.8]);
  assert.deepEqual(lock.get('foreground'), palette.get('foreground'));
  assert.deepEqual(lock.get('accent'), palette.get('accent'));
  assert.deepEqual(lock.get('failure'), palette.get('red'));
});

test('the libadwaita stylesheet redeclares only the approved color variables from palette roles (ADR 0034)', () => {
  const roles = new Map();
  for (const match of readFileSync(resolve(theme, 'default/gtk-4.0.css'), 'utf8').matchAll(/^@define-color mirroros_([a-z]+) (#[0-9a-f]{6});$/gm))
    roles.set(match[1], match[2]);
  const lines = readFileSync(resolve(theme, 'default/libadwaita.css'), 'utf8').split('\n');
  const start = lines.indexOf(':root {');
  assert.ok(start > 0, 'one :root block after the header comment');
  assert.ok(lines.slice(0, start).every(line => /^( ?\/?\*.*)?$/.test(line)), 'only a comment precedes :root');
  assert.deepEqual(lines.slice(lines.indexOf('}')), ['}', '']);
  const variables = new Map();
  for (const line of lines.slice(start + 1, lines.indexOf('}'))) {
    const match = /^  --([a-z-]+): (#[0-9a-f]{6}); \/\* ([a-z]+) \*\/$/.exec(line);
    assert.ok(match, `unexpected libadwaita line: ${line}`);
    assert.equal(variables.has(match[1]), false, `duplicate variable: ${match[1]}`);
    assert.equal(match[2], roles.get(match[3]), `${match[1]} must use mirroros_${match[3]}`);
    variables.set(match[1], match[3]);
  }
  const pairs = ['window', 'view', 'headerbar', 'sidebar', 'secondary-sidebar', 'card', 'dialog', 'popover', 'thumbnail',
    'overview', 'active-toggle'].flatMap(name => [`${name}-bg-color`, `${name}-fg-color`]);
  const semantic = ['accent', 'destructive', 'error', 'success', 'warning']
    .flatMap(name => [`${name}-bg-color`, `${name}-fg-color`, `${name}-color`]);
  const backdrops = ['headerbar-border-color', 'headerbar-backdrop-color', 'sidebar-backdrop-color',
    'secondary-sidebar-backdrop-color'];
  assert.deepEqual([...variables.keys()].sort(), [...pairs, ...semantic, ...backdrops].sort());
  assert.equal(variables.get('window-bg-color'), 'background');
  assert.equal(variables.get('accent-bg-color'), 'accent');
  assert.equal(variables.get('destructive-bg-color'), 'error');
});

test('the Chromium theme color matches the palette background', () => {
  const palette = readFileSync(resolve(theme, 'default/colors.toml'), 'utf8');
  const background = /^background = "#([0-9a-fA-F]{6})"$/m.exec(palette)[1];
  const rgb = background.match(/../g).map(pair => parseInt(pair, 16)).join(',');
  assert.equal(readFileSync(resolve(theme, 'default/chromium.theme'), 'utf8'), `${rgb}\n`);
});

test('the HeidiSQL scheme uses approved roles and meets the contrast contract (ADR 0038)', () => {
  const palette = new Map([...readFileSync(resolve(theme, 'default/colors.toml'), 'utf8')
    .matchAll(/^([a-z_]+) = "(#[0-9a-f]{6})"$/gim)].map(([, key, value]) => [key, value.toLowerCase()]));
  const [header, ...lines] = readFileSync(resolve(theme, 'default/heidisql.colors'), 'utf8').trimEnd().split('\n');
  assert.equal(header, '[ColorScheme]');
  assert.equal(lines.length, 3);
  const active = ['foreground', '#2a3d35', 'light_foreground', 'muted', 'darker_background', 'dark_background',
    'foreground', 'bright_foreground', 'foreground', 'dark_background', 'lighter_background', 'darker_background',
    'accent', 'darker_background', 'cyan', 'magenta', 'background', 'darker_background', 'lighter_background',
    'light_foreground', 'accent', 'accent'];
  const disabled = [...active];
  for (const index of [0, 6, 19]) disabled[index] = 'dark_foreground';
  for (const index of [14, 15, 21]) disabled[index] = 'muted';
  disabled[1] = '#303d36';
  disabled[8] = '#878982';
  disabled[12] = 'selection';
  disabled[13] = 'foreground';
  const luminance = hex => hex.slice(1).match(/../g).map(pair => parseInt(pair, 16) / 255)
    .map(value => value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4)
    .reduce((sum, value, index) => sum + value * [0.2126, 0.7152, 0.0722][index], 0);
  for (const [index, group] of ['active', 'disabled', 'inactive'].entries()) {
    const [key, values] = lines[index].split('=');
    assert.equal(key, `${group}_colors`);
    const colors = values.split(', ');
    assert.deepEqual(colors, (group === 'disabled' ? disabled : active).map(role => palette.get(role) ?? role));
    const pairs = [[20, 9, 3], [6, 9, 4.5], [0, 10, 4.5], [8, 1, 4.5], [13, 12, 4.5], [19, 18, 4.5]];
    for (const [text, background, minimum] of pairs) {
      const a = luminance(colors[text]);
      const b = luminance(colors[background]);
      const threshold = group === 'disabled' && [0, 6, 8, 19].includes(text) ? 3 : minimum;
      assert.ok((Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05) >= threshold,
        `${group} roles ${text}/${background} must reach ${threshold}:1`);
    }
  }
});

test('every published btop theme maps the full key set to palette roles', () => {
  const load = ['green', 'bright_yellow', 'red'];
  const expected = {
    main_bg: 'background', main_fg: 'foreground', title: 'bright_foreground', hi_fg: 'cyan', selected_bg: 'selection',
    selected_fg: 'bright_foreground', inactive_fg: 'muted', graph_text: 'dark_foreground',
    meter_bg: 'lighter_background', proc_misc: 'cyan', cpu_box: 'muted', mem_box: 'muted', net_box: 'muted',
    proc_box: 'muted', div_line: 'muted', proc_pause_bg: 'selection', proc_follow_bg: 'selection',
    proc_banner_bg: 'selection', proc_banner_fg: 'bright_foreground', followed_bg: 'selection',
    followed_fg: 'bright_foreground',
  };
  for (const [name, colors] of Object.entries({
    temp: load, cpu: load, used: load, process: load, free: ['green', 'green', 'bright_green'],
    cached: ['cyan', 'cyan', 'bright_cyan'], available: ['blue', 'blue', 'bright_blue'],
    download: ['cyan', 'cyan', 'bright_cyan'], upload: ['magenta', 'magenta', 'bright_magenta'],
  })) ['start', 'mid', 'end'].forEach((stop, index) => { expected[`${name}_${stop}`] = colors[index]; });
  for (const slug of ['default', 'tokyo-night']) {
    const palette = new Map([...readFileSync(resolve(theme, slug, 'colors.toml'), 'utf8')
      .matchAll(/^([a-z_]+) = "(#[0-9a-f]{6})"$/gim)].map(([, key, value]) => [key, value]));
    const [header, ...lines] = readFileSync(resolve(theme, slug, 'btop.theme'), 'utf8').trimEnd().split('\n');
    assert.match(header, /^# MirrorOS btop colors/);
    const actual = lines.map(line => /^theme\[([a-z_]+)\]="(#[0-9a-fA-F]{6})"$/.exec(line)?.slice(1) ?? line);
    assert.equal(actual.length, Object.keys(expected).length, `${slug} has no duplicate or missing key`);
    assert.deepEqual(Object.fromEntries(actual),
      Object.fromEntries(Object.entries(expected).map(([key, role]) => [key, palette.get(role)])));
  }
});

test('the Omarchy MIT notice is retained with the palette', () => {
  const notice = readFileSync(resolve(theme, 'default/LICENSE.omarchy'), 'utf8');
  assert.match(notice, /Copyright \(c\) David Heinemeier Hansson/);
  assert.match(notice, /Permission is hereby granted, free of charge/);
  assert.match(notice, /THE SOFTWARE IS PROVIDED "AS IS"/);
  assert.equal(notice, readFileSync(resolve(root, 'capabilities/desktop/shell/LICENSE.omarchy'), 'utf8'));
});
