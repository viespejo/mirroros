// Exercise the QML record builder with synthetic compositor and registry data.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../../../../capabilities/desktop/shell/services/KeybindingHelp.qml', import.meta.url), 'utf8');
const start = source.indexOf('  function buildRecords(registryText) {');
const end = source.indexOf('\n  // Selector options', start);
assert.ok(start >= 0 && end > start);
const buildRecords = source.slice(start, end).trim();

function build(binds) {
  const root = {
    bindsJson: binds,
    parseRegistry: () => ({ byKeys: { 'SUPER+D': 'menu.apps', 'SUPER+C': 'clipboard.copy', 'SUPER+V': 'clipboard.paste',
      PRINT: 'screenshot.capture', 'SUPER+CTRL+ALT+C': 'screenshot.capture-alt', 'SUPER+CTRL+C': 'menu.capture',
      'SUPER+PRINT': 'screenshot.color', 'SUPER+ALT+PRINT': 'screenshot.ocr' }, entries: [] }),
    keysFor: bind => bind.keys || (bind.key ? `SUPER + ${bind.key}` : 'SUPER + '),
    canonicalKeys: keys => keys.replaceAll(' ', '').toUpperCase(),
    matchWithoutKey: bind => bind.description === 'Workspace' ? { id: 'workspace.2', keys: 'SUPER + code:11' } : null,
  };
  runInNewContext(`(${buildRecords})("")`, { root });
  return JSON.parse(JSON.stringify(root.records));
}

test('duplicate keyed rows remain visible but cannot dispatch the registered action', () => {
  const rows = build([{ key: 'D', description: 'Apps' }, { key: 'D', description: 'Personal' }, { key: 'X', description: 'Other' }]);
  assert.deepEqual(rows.map(row => [row.description, row.id, row.launchable]), [
    ['Apps', '', false], ['Personal', '', false], ['Other', '', false],
  ]);
});

test('clipboard help lists unique actions but disables ambiguous copy and paste chords', () => {
  const unique = build([{ key: 'C', description: 'Universal copy' }, { key: 'V', description: 'Universal paste' }]);
  assert.deepEqual(unique.map(row => [row.id, row.launchable]), [['clipboard.copy', true], ['clipboard.paste', true]]);
  const duplicate = build([
    { key: 'C', description: 'Universal copy' }, { key: 'C', description: 'Personal copy' },
    { key: 'V', description: 'Universal paste' }, { key: 'V', description: 'Personal paste' },
  ]);
  assert.equal(duplicate.length, 4);
  for (const row of duplicate) assert.deepEqual([row.id, row.launchable], ['', false]);
});

test('screenshot help lists unique capture actions and refuses duplicate chords', () => {
  const binds = [
    { key: 'PRINT', keys: 'PRINT', description: 'Screenshot' },
    { key: 'C', keys: 'SUPER + CTRL + ALT + C', description: 'Screenshot' },
    { key: 'C', keys: 'SUPER + CTRL + C', description: 'Capture menu' },
    { key: 'PRINT', keys: 'SUPER + PRINT', description: 'Color' },
    { key: 'PRINT', keys: 'SUPER + ALT + PRINT', description: 'Text' },
  ];
  assert.deepEqual(build(binds).map(row => [row.id, row.launchable]), [
    ['screenshot.capture', true], ['screenshot.capture-alt', true], ['menu.capture', true],
    ['screenshot.color', true], ['screenshot.ocr', true],
  ]);
  for (const bind of binds) {
    const rows = build([bind, { ...bind, description: 'Personal capture' }]);
    assert.equal(rows.length, 2);
    for (const row of rows) assert.deepEqual([row.id, row.launchable], ['', false]);
  }
});

test('notification comma chords match Omarchy v4.5.0 with native IPC and no panel route', () => {
  const desktop = new URL('../../../../capabilities/desktop/', import.meta.url);
  const bindings = readFileSync(new URL('compositor/providers/hyprland/shell-bindings.lua', desktop), 'utf8');
  const shell = readFileSync(new URL('shell/shell.qml', desktop), 'utf8');
  const service = readFileSync(new URL('shell/notifications/Service.qml', desktop), 'utf8');
  const expected = [
    ['SUPER + comma', 'act'],
    ['SUPER + SHIFT + comma', 'dismissAll'],
    ['SUPER + CTRL + comma', 'keyboard'],
    ['SUPER + ALT + comma', 'dismissOne'],
    ['SUPER + SHIFT + ALT + comma', 'showHistory'],
    ['SUPER + CTRL + ALT + comma', 'toggleDnd'],
  ];
  const registered = [...bindings.matchAll(/MirrorOSKeys\.bind\("[^"]+", "([^"]+comma)", "[^"]+",\s*shell_ipc\("notifications", "(\w+)"\)\)/g)];
  assert.deepEqual(registered.map(match => match.slice(1)), expected);
  for (const [, method] of expected) assert.ok(service.includes(`    function ${method}(): string`), method);
  assert.doesNotMatch(bindings, /notifications\.panel|panel\.notifications/);
  assert.doesNotMatch(shell, /panel\.notifications/);
});

test('duplicate keyless matches are not launchable; unique matches remain launchable', () => {
  const rows = build([{ key: '', description: 'Workspace' }, { key: '', description: 'Workspace' }, { key: 'D', description: 'Apps' }]);
  assert.deepEqual(rows.map(row => [row.id, row.launchable]), [['', false], ['', false], ['menu.apps', true]]);
});

function qmlFunction(name) {
  const begin = source.indexOf(`  function ${name}(`);
  const finish = source.indexOf('\n  }\n', begin);
  assert.ok(begin >= 0 && finish > begin, name);
  return source.slice(begin, finish + 4).trim();
}

test('physical keycodes use readable labels only in help options', () => {
  const root = {};
  runInNewContext(['displayKeys', 'optionFor', 'recordForSelection']
    .map(name => `root.${name} = ${qmlFunction(name)};`).join('\n'), { root });
  const labels = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '='];
  const codes = Object.fromEntries(labels.map((label, index) => [index + 10, label]));
  for (const [code, label] of Object.entries({ ...codes, 34: '[', 35: ']', 49: '`', 111: 'Up', 113: 'Left', 114: 'Right', 116: 'Down', 201: 'F23', 999: 'code:999' })) {
    assert.equal(root.displayKeys(`SUPER + SHIFT + code:${code}`), `SUPER + SHIFT + ${label}`);
  }
  assert.equal(root.displayKeys('code:49'), '`');
  assert.equal(root.displayKeys('SUPER + L'), 'SUPER + L');

  const physical = { keys: 'SUPER + code:201', id: 'menu.physical', description: 'Menu', launchable: true };
  const symbolic = { ...physical, keys: 'SUPER + F23', id: 'menu.symbolic' };
  const option = 'SUPER + F23 → Menu';
  root.records = [physical];
  assert.equal(root.optionFor(physical), option);
  assert.equal(root.recordForSelection(option), physical);
  assert.equal(physical.keys, 'SUPER + code:201');
  root.records.push(symbolic);
  assert.equal(root.recordForSelection(option), null);
});

test('mouse, wheel, lid and multimedia labels preserve the original help record', () => {
  const root = {};
  runInNewContext(['displayKeys', 'optionFor', 'recordForSelection']
    .map(name => `root.${name} = ${qmlFunction(name)};`).join('\n'), { root });
  for (const [keys, label] of [
    ['SUPER + mouse:272', 'SUPER + Left mouse button'],
    ['SUPER + mouse:273', 'SUPER + Right mouse button'],
    ['mouse:274', 'Middle mouse button'],
    ['SUPER + ALT + mouse_up', 'SUPER + ALT + Scroll up'],
    ['mouse_down', 'Scroll down'],
    ['switch:on:Lid Switch', 'Lid closed'],
    ['switch:off:Lid Switch', 'Lid opened'],
    ['SHIFT + XF86AudioRaiseVolume', 'SHIFT + Volume up'],
    ['XF86AudioMicMute', 'Mute microphone'],
    ['XF86AudioPrev', 'Previous track'],
    ['XF86MonBrightnessDown', 'Brightness down'],
    ['XF86PowerOff', 'Power button'],
    ['mouse:299', 'mouse:299'],
    ['switch:on:Other Switch', 'switch:on:Other Switch'],
    ['XF86Unknown', 'XF86Unknown'],
    ['constructor', 'constructor'],
  ]) assert.equal(root.displayKeys(keys), label);

  const mouse = { keys: 'SUPER + mouse:272', id: '', description: 'Move window', launchable: false };
  root.records = [mouse];
  const option = 'SUPER + Left mouse button → Move window\tNot launchable from help';
  assert.equal(root.optionFor(mouse), `\t${option}`);
  assert.equal(root.recordForSelection(option), mouse);
  assert.equal(mouse.keys, 'SUPER + mouse:272');
  assert.equal(mouse.launchable, false);
});

test('keyless bar panel chords resolve to their own entry beside workspace digits', () => {
  const root = {};
  runInNewContext(['canonicalKeys', 'canonicalModifiers', 'matchWithoutKey']
    .map(name => `root.${name} = ${qmlFunction(name).replace(/^function \w+/, 'function')};`).join('\n'), { root });
  const entries = [{ id: 'panel.bluetooth', keys: 'SUPER + CTRL + B', description: 'Bluetooth',
    modifiers: root.canonicalModifiers(root.canonicalKeys('SUPER + CTRL + B')) },
  { id: 'clipboard.history', keys: 'SUPER + CTRL + V', description: 'Clipboard history',
    modifiers: root.canonicalModifiers(root.canonicalKeys('SUPER + CTRL + V')) }];
  for (let n = 1; n <= 9; n++) {
    for (const [id, keys, description] of [
      [`panel.at-${n}`, `SUPER + CTRL + code:${n + 9}`, `Bar panel ${n}`],
      [`workspace.${n}`, `SUPER + code:${n + 9}`, 'Switch to workspace'],
    ]) {
      const canonical = root.canonicalKeys(keys);
      entries.push({ id, keys, description, modifiers: root.canonicalModifiers(canonical) });
    }
  }
  for (let n = 1; n <= 9; n++) {
    root.keysFor = () => 'SUPER + CTRL + ';
    assert.equal(runInNewContext('root.matchWithoutKey(bind, entries)', { root, entries, bind: { description: `Bar panel ${n}` } }).id, `panel.at-${n}`);
  }
  assert.equal(runInNewContext('root.matchWithoutKey(bind, entries)', { root, entries, bind: { description: 'Bluetooth' } }).id, 'panel.bluetooth');
  assert.equal(runInNewContext('root.matchWithoutKey(bind, entries)', { root, entries, bind: { description: 'Clipboard history' } }).id, 'clipboard.history');
  root.keysFor = () => 'SUPER + ';
  assert.equal(runInNewContext('root.matchWithoutKey(bind, entries)', { root, entries, bind: { description: 'Bar panel 1' } }), null);
});
