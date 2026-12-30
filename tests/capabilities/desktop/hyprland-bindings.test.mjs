// Static contracts of the delivered Hyprland bindings, run with a Lua interpreter and a recording `hl` stub.
// They check the approved key table before delivery; runtime behavior in Hyprland is an attended session check.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const provider = path.join(root, 'capabilities/desktop/compositor/providers/hyprland');
const shell = path.join(root, 'capabilities/desktop/shell');
const lua = ['lua5.4', 'lua'].find(name => spawnSync(name, ['-v']).status === 0);

// The stub records every hl.bind as "keys<TAB>description<TAB>options<TAB>dispatcher"; dispatchers are tables that
// name the dsp call and its exec command. The configuration is loaded twice, as at a reload.
const stub = `
local out = {}
local function described(name, args)
  if name == "exec_cmd" then return { kind = "exec", command = args } end
  if name == "global" then return { kind = "global", command = "global " .. args } end
  return { kind = name, args = args }
end
local dsp = setmetatable({}, { __index = function(_, family)
  local value = setmetatable({}, {
    __index = function(_, call) return function(args) return described(family .. "." .. call, args) end end,
    __call = function(_, args) return described(family, args) end,
  })
  return value
end })
hl = {
  dsp = dsp,
  bind = function(keys, dispatcher, opts)
    local flags = {}
    for name, value in pairs(opts or {}) do if name ~= "description" then flags[#flags + 1] = name .. "=" .. tostring(value) end end
    table.sort(flags)
    local text = type(dispatcher) == "function" and "function" or (dispatcher.command or dispatcher.kind)
    out[#out + 1] = keys .. "\\t" .. tostring(opts and opts.description) .. "\\t" .. table.concat(flags, ",") .. "\\t" .. text
  end,
  config = function() end, dispatch = function() end, get_config = function() end, layer_rule = function() end,
  on = function() end,
}
local mode = arg[1]
for load = 1, 2 do
  out = {}
  MirrorOSStageBindings = mode == "replacement" or mode == "replacement-invalid"
  dofile(arg[2] .. "/shell-bindings.lua")
  if mode == "duplicate" then MirrorOSKeys.bind("extra.duplicate", "SHIFT + SUPER + i", "Duplicate", "x") end
  dofile(arg[2] .. "/window-bindings.lua")
  if mode == "recording-actions" then
    local events = {}
    hl.dispatch = function(action) events[#events + 1] = action.command end
    local entries = MirrorOSKeys.entries
    local pan = assert(entries['recording.pan-left'])
    local release = assert(entries['recording.pan-left-release'])
    local fast = assert(entries['recording.pan-left-fast'])
    local fast_release = assert(entries['recording.pan-left-fast-release'])
    assert(pan.keys == release.keys and fast.keys == fast_release.keys)
    assert(not pan.launchable and not release.launchable and not fast.launchable and not fast_release.launchable)
    assert(release.options.release and release.options.transparent and release.options.ignore_mods and release.options.non_consuming)
    release.dispatcher()
    MirrorOSKeys.dispatch('recording.pan-left')
    assert(#events == 0)
    fast.dispatcher()
    release.dispatcher()
    assert(#events == 1 and events[1] == 'reel zoom-pan left --hold --fast')
    fast_release.dispatcher()
    assert(#events == 2 and events[2] == 'reel zoom-pan --stop')
    pan.dispatcher()
    release.dispatcher()
    assert(events[3] == 'reel zoom-pan left --hold' and events[4] == 'reel zoom-pan --stop')
    pan.dispatcher()
    MirrorOSStopRecordingPan()
    assert(events[5] == 'reel zoom-pan left --hold' and events[6] == 'reel zoom-pan --stop')
    local ok, err = pcall(MirrorOSKeys.bind, 'recording.duplicate-release', 'ALT + CTRL + code:113', 'Duplicate', {}, { release = true })
    assert(not ok and err:find('repeated chord', 1, true), err)
  end
  if mode == "music-action" then
    local events, queries = {}, 0
    local window = {}
    local windows = {}
    hl.get_windows = function(filters)
      assert(filters.class == 'mirroros-cliamp')
      queries = queries + 1
      return windows
    end
    hl.dispatch = function(action) events[#events + 1] = action end
    local open = MirrorOSKeys.entries['music.open'].dispatcher
    open()
    windows = { window }
    open()
    windows = {}
    open()
    assert(queries == 3 and #events == 3)
    for _, index in ipairs({ 1, 3 }) do
      assert(events[index].kind == 'exec')
      assert(events[index].command == 'mirroros-launch -- foot --app-id=mirroros-cliamp -e cliamp')
    end
    assert(events[2].kind == 'focus' and events[2].args.window == window)
  end
  if mode == "window-actions" then
    local function expect(id, kind, value)
      local action = assert(MirrorOSKeys.entries[id]).dispatcher
      assert(action.kind == kind and action.args == value, id)
    end
    local prev = MirrorOSKeys.entries['workspace.monitor-prev']
    local next = MirrorOSKeys.entries['workspace.monitor-next']
    assert(prev.keys == 'SUPER + Next' and prev.dispatcher.args.workspace == 'm-1')
    assert(next.keys == 'SUPER + Prior' and next.dispatcher.args.workspace == 'm+1')
    local wheel_prev = MirrorOSKeys.entries['workspace.scroll-prev']
    local wheel_next = MirrorOSKeys.entries['workspace.scroll-next']
    assert(wheel_prev.keys == 'SUPER + mouse_down' and wheel_prev.dispatcher.args.workspace == 'm-1')
    assert(wheel_next.keys == 'SUPER + mouse_up' and wheel_next.dispatcher.args.workspace == 'm+1')
    assert(MirrorOSKeys.entries['workspace.cycle-layout-prev'].dispatcher.command == '/usr/share/mirroros/compositor/workspace-layout --reverse')
    expect('qconsole.toggle', 'workspace.toggle_special', 'qconsole')
    local move = MirrorOSKeys.entries['qconsole.move'].dispatcher.args
    assert(move.workspace == 'special:qconsole' and move.follow == false)
    local events = {}
    hl.dispatch = function(action) events[#events + 1] = action end
    local workspace, special
    hl.get_active_workspace = function() return workspace end
    hl.get_active_special_workspace = function() return special end
    local split = MirrorOSKeys.entries['window.split']
    assert(split.keys == 'SUPER + J')
    split.dispatcher()
    for _, layout in ipairs({ 'scrolling', 'master', 'monocle' }) do
      workspace = { tiled_layout = layout }
      split.dispatcher()
    end
    workspace = { tiled_layout = 'dwindle' }
    special = { tiled_layout = 'scrolling' }
    split.dispatcher()
    assert(#events == 0)
    special = nil
    split.dispatcher()
    workspace = { tiled_layout = 'monocle' }
    special = { tiled_layout = 'dwindle' }
    split.dispatcher()
    assert(#events == 2)
    for _, action in ipairs(events) do assert(action.kind == 'layout' and action.args == 'togglesplit') end
    events, workspace, special = {}, nil, nil
    local orient = MirrorOSKeys.entries['master.orientation'].dispatcher
    orient()
    for _, layout in ipairs({ 'dwindle', 'scrolling', 'monocle' }) do
      workspace = { tiled_layout = layout }
      orient()
    end
    assert(#events == 0)
    workspace.tiled_layout = 'master'
    orient()
    assert(#events == 1 and events[1].kind == 'layout' and events[1].args == 'orientationnext')
    special = { tiled_layout = 'monocle' }
    orient()
    assert(#events == 1)
    for id, message in pairs({
      ['scrolling.width-next'] = 'colresize +conf', ['scrolling.width-prev'] = 'colresize -conf',
      ['scrolling.column-left'] = 'consume_or_expel prev', ['scrolling.column-right'] = 'consume_or_expel next',
    }) do
      events = {}
      local action = MirrorOSKeys.entries[id].dispatcher
      workspace, special = nil, nil
      action()
      for _, layout in ipairs({ 'dwindle', 'master', 'monocle' }) do
        workspace = { tiled_layout = layout }
        action()
      end
      workspace.tiled_layout = 'scrolling'
      special = { tiled_layout = 'dwindle' }
      action()
      assert(#events == 0, id)
      special = nil
      action()
      assert(#events == 1 and events[1].kind == 'layout' and events[1].args == message, id)
    end
    events = {}
    local window = { floating = false, workspace = { tiled_layout = 'dwindle' } }
    hl.get_active_window = function() return window end
    for _, spec in ipairs({ { 'left', 'l', -32, 0 }, { 'right', 'r', 32, 0 }, { 'up', 'u', 0, -32 }, { 'down', 'd', 0, 32 } }) do
      local move = MirrorOSKeys.entries['window.swap-' .. spec[1]].dispatcher
      window.floating = false
      events = {}
      move()
      assert(#events == 1 and events[1].kind == 'window.swap' and events[1].args.direction == spec[2])
      window.floating = true
      events = {}
      move()
      assert(#events == 1 and events[1].kind == 'window.move' and events[1].args.relative == true)
      assert(events[1].args.x == spec[3] and events[1].args.y == spec[4])
    end
    window.floating = false
    events = {}
    MirrorOSKeys.entries['window.cycle-prev'].dispatcher()
    assert(#events == 2 and events[1].kind == 'window.alter_zorder' and events[1].args.mode == 'bottom')
    assert(events[2].kind == 'window.cycle_next' and events[2].args.next == false)
    events = {}
    MirrorOSKeys.entries['window.cycle-next'].dispatcher()
    assert(#events == 2 and events[1].kind == 'window.cycle_next' and events[2].kind == 'window.bring_to_top')

    window.workspace.tiled_layout = 'monocle'
    for id, next in pairs({ ['window.cycle-next'] = true, ['window.cycle-prev'] = false }) do
      events = {}
      MirrorOSKeys.entries[id].dispatcher()
      assert(#events == 1 and events[1].kind == 'window.cycle_next')
      assert(events[1].args.tiled == true and events[1].args.next == next)
    end
    window.floating = true
    events = {}
    MirrorOSKeys.entries['window.cycle-prev'].dispatcher()
    assert(#events == 2 and events[1].kind == 'window.alter_zorder' and events[2].args.tiled == nil)
  end
  dofile(arg[2] .. "/hardware-bindings.lua")
  dofile(arg[2] .. "/clipboard-bindings.lua")
  dofile(arg[2] .. "/omasnap/screenshot-bindings.lua")
  if mode == "duplicate-id" then MirrorOSKeys.bind("audio.raise", "SUPER + F11", "Duplicate id", "x") end
  if mode == "hardware-duplicate" then MirrorOSKeys.bind("extra.hardware", "ALT + SUPER + slash", "Duplicate", "x") end
  if mode == "replacement" or mode == "replacement-invalid" then
    assert(#out == 0)
    if mode == "replacement" then
      assert(not pcall(MirrorOSKeys.replace, "window.close", "Invalid", "not-a-dispatcher"))
      MirrorOSKeys.replace("window.close", "Personal close action", hl.dsp.exec_cmd("personal-command"))
      assert(not pcall(MirrorOSKeys.replace, "window.close", "Again", "x"))
    else
      assert(not pcall(MirrorOSKeys.replace, "unknown.id", "Unknown", "x"))
    end
    MirrorOSKeys.finalize()
    MirrorOSKeys.export()
  end
  if mode == "personal" or mode == "personal-export" then
    MirrorOSKeys.bind("personal.example", "SUPER + F12", "Personal example", hl.dsp.exec_cmd("personal-command"))
    if mode == "personal-export" then MirrorOSKeys.export() end
  end
  if mode == "personal-error" or mode == "personal-error-export" then
    local ok = pcall(function()
      MirrorOSKeys.bind("personal.partial", "SUPER + F12", "Partial personal binding", hl.dsp.exec_cmd("personal-command"))
      error("synthetic failure after binding")
    end)
    assert(not ok)
    if mode == "personal-error-export" then MirrorOSKeys.export() end
  end
  if mode == "personal-duplicate" then MirrorOSKeys.bind("personal.duplicate", "SUPER + K", "Duplicate", "x") end
end
for _, line in ipairs(out) do print(line) end
`;

function load(mode = 'normal') {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mirroros-bindings-'));
  try {
    fs.writeFileSync(path.join(dir, 'stub.lua'), stub);
    const result = spawnSync(lua, [path.join(dir, 'stub.lua'), mode, provider], {
      encoding: 'utf8', env: { PATH: process.env.PATH, XDG_RUNTIME_DIR: dir, HYPRLAND_INSTANCE_SIGNATURE: 'test-instance' },
    });
    const registry = fs.existsSync(path.join(dir, 'mirroros-keybindings.tsv'))
      ? fs.readFileSync(path.join(dir, 'mirroros-keybindings.tsv'), 'utf8') : null;
    return { ...result, registry, leftovers: fs.readdirSync(dir).filter(name => name !== 'stub.lua') };
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const chord = keys => {
  const parts = keys.split('+').map(part => part.trim().toUpperCase().replace(/^CONTROL$/, 'CTRL'));
  const mods = parts.filter(part => ['SUPER', 'SHIFT', 'CTRL', 'ALT'].includes(part)).sort();
  return [...mods, parts.find(part => !['SUPER', 'SHIFT', 'CTRL', 'ALT'].includes(part))].join('+');
};

const loaded = lua ? load() : null;
const bindings = loaded ? loaded.stdout.trim().split('\n').map(line => {
  const [keys, description, options, action] = line.split('\t');
  return { keys, chord: chord(keys), description, options, action };
}) : [];
const isRelease = binding => binding.options.split(',').includes('release=true');
const pressBindings = bindings.filter(binding => !isRelease(binding));
const byChord = new Map(pressBindings.map(binding => [binding.chord, binding]));

test('the bindings load twice without error and no source unbinds at runtime', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(loaded.status, 0, loaded.stderr);
  assert.equal(bindings.length, 226);
  for (const file of ['shell-bindings.lua', 'window-bindings.lua', 'hardware-bindings.lua', 'clipboard-bindings.lua', 'hyprland.lua', 'defaults.lua']) {
    const code = fs.readFileSync(path.join(provider, file), 'utf8').split('\n').filter(line => !/^\s*--/.test(line)).join('\n');
    assert.doesNotMatch(code, /unbind/, file);
    assert.doesNotMatch(code, /\brequire\s*\(\s*["'][^"']*bindings/, file);
  }
  assert.match(fs.readFileSync(path.join(provider, 'shell-bindings.lua'), 'utf8'), /^MirrorOSKeys = \{ entries = \{\}, chords = \{\}, pending = \{\}, staged = MirrorOSStageBindings == true \}$/m);
});

test('no chord is bound twice in either phase and the helper rejects a repeated chord', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(new Set(bindings.map(binding => `${binding.chord}:${isRelease(binding)}`)).size, bindings.length);
  const duplicate = load('duplicate');
  assert.notEqual(duplicate.status, 0);
  assert.match(duplicate.stderr, /repeated chord SHIFT \+ SUPER \+ i/);
});

test('hardware ids and chords cannot be registered twice', { skip: !lua && 'no Lua interpreter' }, () => {
  for (const [mode, message] of [['duplicate-id', /repeated binding id: audio.raise/], ['hardware-duplicate', /repeated chord ALT \+ SUPER \+ slash/]]) {
    const result = load(mode);
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, message);
  }
});

test('hardware bindings use only owned commands with the approved chords and options', { skip: !lua && 'no Lua interpreter' }, () => {
  const expected = [
    ['XF86AudioRaiseVolume', 'volume raise', true], ['XF86AudioLowerVolume', 'volume lower', true],
    ['XF86AudioMute', 'volume mute-toggle'], ['XF86AudioMicMute', 'volume mic-mute'],
    ['SHIFT+XF86AudioMute', 'audio-device cycle'],
    ['ALT+XF86AudioRaiseVolume', 'volume +1', true], ['ALT+XF86AudioLowerVolume', 'volume -1', true],
    ['XF86MonBrightnessUp', 'brightness +5%', true], ['XF86MonBrightnessDown', 'brightness 5%-', true],
    ['SHIFT+XF86MonBrightnessUp', 'brightness max', true], ['SHIFT+XF86MonBrightnessDown', 'brightness min', true],
    ['ALT+XF86MonBrightnessUp', 'brightness +1%', true], ['ALT+XF86MonBrightnessDown', 'brightness 1%-', true],
    ['XF86AudioNext', 'media next'], ['ALT+XF86AudioPlay', 'media next'],
    ['XF86AudioPause', 'media play-pause'], ['XF86AudioPlay', 'media play-pause'],
    ['XF86AudioPrev', 'media previous'], ['ALT+SHIFT+XF86AudioPlay', 'media previous'],
    ['SUPER+CTRL+Delete', 'display laptop'], ['SUPER+CTRL+ALT+Delete', 'display mirror'],
    ['SUPER+slash', 'display scale up'], ['SUPER+ALT+slash', 'display scale down'],
    ['switch:on:Lid Switch', 'display clamshell close'], ['switch:off:Lid Switch', 'display clamshell open'],
  ];
  assert.equal(bindings.filter(binding => binding.action.startsWith('/usr/share/mirroros/hardware/')).length, expected.length);
  for (const [keys, command, repeats] of expected) {
    const binding = byChord.get(chord(keys));
    assert.ok(binding, keys);
    assert.equal(binding.action, '/usr/share/mirroros/hardware/' + command);
    assert.equal(binding.options.includes('locked=true'), !keys.startsWith('SUPER'));
    assert.equal(binding.options.includes('repeating=true'), repeats === true);
  }
  const entry = fs.readFileSync(path.join(provider, 'hyprland.lua'), 'utf8');
  assert.ok(entry.indexOf('/hypr/defaults.lua') < entry.indexOf('/hypr/hardware-bindings.lua'));
  assert.ok(entry.indexOf('/hypr/hardware-bindings.lua') < entry.indexOf('/hypr/personal-loader.lua'));
});

test('a configuration reload syncs the clamshell state only once monitors exist', { skip: !lua && 'no Lua interpreter' }, () => {
  execFileSync(lua, ['-e', `
    local events, commands, monitors = {}, {}, {}
    MirrorOSKeys = { staged = true, bind = function() end }
    hl = {
      dsp = { exec_cmd = function(command) return command end },
      on = function(name, fn) assert(events[name] == nil); events[name] = fn end,
      get_monitors = function() return monitors end,
      exec_cmd = function(command) commands[#commands + 1] = command end,
    }
    dofile(arg[1] .. '/hardware-bindings.lua')
    assert(#commands == 0)
    events['config.reloaded']()
    assert(#commands == 0)
    monitors = { {} }
    events['config.reloaded']()
    assert(#commands == 1 and commands[1] == '/usr/share/mirroros/hardware/display clamshell sync')
  `, '-', provider], { input: '', encoding: 'utf8' });
});

test('personal registry additions require a new export and reject product chords', { skip: !lua && 'no Lua interpreter' }, () => {
  const withoutExport = load('personal');
  assert.equal(withoutExport.status, 0, withoutExport.stderr);
  assert.match(withoutExport.stdout, /SUPER \+ F12\tPersonal example/);
  assert.doesNotMatch(withoutExport.registry, /personal\.example/);
  const withExport = load('personal-export');
  assert.equal(withExport.status, 0, withExport.stderr);
  assert.match(withExport.registry, /personal\.example\tSUPER \+ F12\tPersonal example/);
  const duplicate = load('personal-duplicate');
  assert.notEqual(duplicate.status, 0);
  assert.match(duplicate.stderr, /repeated chord SUPER \+ K/);
});

test('a personal error can leave a binding registered after the last export', { skip: !lua && 'no Lua interpreter' }, () => {
  const failed = load('personal-error');
  assert.equal(failed.status, 0, failed.stderr);
  assert.match(failed.stdout, /SUPER \+ F12\tPartial personal binding/);
  assert.doesNotMatch(failed.registry, /personal\.partial/);
  const exported = load('personal-error-export');
  assert.equal(exported.status, 0, exported.stderr);
  assert.match(exported.registry, /personal\.partial\tSUPER \+ F12\tPartial personal binding/);
});

test('staged replacements bind once and export the selected action', { skip: !lua && 'no Lua interpreter' }, () => {
  const replaced = load('replacement');
  assert.equal(replaced.status, 0, replaced.stderr);
  assert.match(replaced.stdout, /^SUPER \+ W\tPersonal close action\t\tpersonal-command$/m);
  assert.equal(replaced.stdout.trim().split('\n').length, bindings.length);
  assert.match(replaced.registry, /^window\.close\tSUPER \+ W\tPersonal close action$/m);
  const invalid = load('replacement-invalid');
  assert.equal(invalid.status, 0, invalid.stderr);
  assert.match(invalid.registry, /^window\.close\tSUPER \+ W\tClose window$/m);
});

test('every approved non-hardware key is bound with a description', { skip: !lua && 'no Lua interpreter' }, () => {
  const required = [
    'SUPER+SPACE', 'SHIFT+SUPER+CODE:201', 'SUPER+D', 'ALT+SUPER+SPACE', 'SUPER+ESCAPE', 'XF86POWEROFF', 'SUPER+K', 'CTRL+SUPER+SPACE', 'CTRL+SHIFT+SUPER+SPACE',
    'SUPER+I', 'SHIFT+SUPER+I', 'SUPER+COMMA', 'SHIFT+SUPER+COMMA', 'CTRL+SUPER+COMMA', 'ALT+SUPER+COMMA',
    'ALT+SHIFT+SUPER+COMMA', 'ALT+CTRL+SUPER+COMMA', 'SUPER+APOSTROPHE', 'ALT+SUPER+APOSTROPHE', 'CTRL+SUPER+L', 'SUPER+RETURN',
    'ALT+SUPER+RETURN', 'SUPER+L', 'SHIFT+SUPER+L', 'SUPER+M', 'SUPER+W', 'SUPER+Q', 'SUPER+J', 'SUPER+P', 'SUPER+T', 'SUPER+F', 'ALT+SUPER+F', 'SUPER+TAB',
    'SUPER+S', 'ALT+SUPER+S', 'SUPER+CODE:49', 'SHIFT+SUPER+CODE:49', 'SUPER+G', 'ALT+SUPER+G', 'ALT+SUPER+TAB',
    'SUPER+PRIOR', 'SUPER+NEXT', 'SUPER+R', 'SHIFT+SUPER+R', 'SUPER+CODE:34', 'SUPER+CODE:35', 'SHIFT+SUPER+M',
    'SUPER+O', 'CTRL+SUPER+F', 'ALT+CTRL+DELETE', 'SUPER+BACKSPACE',
    'SHIFT+SUPER+BACKSPACE', 'ALT+CTRL+SUPER+F',
    'ALT+SHIFT+SUPER+TAB', 'CTRL+SUPER+LEFT', 'CTRL+SUPER+RIGHT', 'ALT+TAB', 'ALT+SHIFT+TAB', 'ALT+CTRL+TAB',
    'ALT+CTRL+SHIFT+TAB', 'CTRL+SUPER+Z', 'ALT+CTRL+SUPER+Z', 'SUPER+MOUSE:272', 'SUPER+MOUSE:273',
    'SUPER+MOUSE_DOWN', 'SUPER+MOUSE_UP', 'ALT+SUPER+MOUSE_DOWN', 'ALT+SUPER+MOUSE_UP',
    'CTRL+SUPER+A', 'CTRL+SUPER+B', 'CTRL+SUPER+D', 'CTRL+SUPER+N', 'CTRL+SUPER+P',
    'ALT+CTRL+SUPER+D', 'ALT+CTRL+SUPER+W', 'ALT+CTRL+SUPER+E',
    'CTRL+SUPER+R', 'ALT+CTRL+SUPER+R', 'CTRL+SHIFT+SUPER+R',
    'SHIFT+SUPER+F', 'ALT+SHIFT+SUPER+F',
    'SHIFT+SUPER+B', 'SHIFT+SUPER+RETURN', 'ALT+SHIFT+SUPER+B', 'ALT+SHIFT+SUPER+M',
    'CTRL+SUPER+E', 'CTRL+SUPER+T', 'SHIFT+SUPER+T',
    'SUPER+A', 'SUPER+C', 'SUPER+V', 'SUPER+X', 'CTRL+SUPER+V',
    'PRINT', 'ALT+CTRL+SUPER+C', 'CTRL+SUPER+C', 'SUPER+PRINT', 'ALT+SUPER+PRINT', 'CTRL+SUPER+PRINT', 'CTRL+SUPER+W',
    'ALT+PRINT', 'ALT+SUPER+O', 'ALT+SUPER+R', 'ALT+CTRL+CODE:21', 'ALT+CTRL+CODE:20',
    'ALT+CTRL+CODE:19', 'ALT+CTRL+CODE:17', 'ALT+CTRL+MOUSE_UP', 'ALT+CTRL+MOUSE_DOWN',
    ...[113, 114, 111, 116].flatMap(code => [`ALT+CTRL+CODE:${code}`, `ALT+CTRL+SHIFT+CODE:${code}`]),
  ];
  for (let n = 1; n <= 9; n++) required.push(`CTRL+SUPER+CODE:${n + 9}`);
  for (const direction of ['LEFT', 'RIGHT', 'UP', 'DOWN'])
    required.push(`SUPER+${direction}`, `SHIFT+SUPER+${direction}`, `ALT+SHIFT+SUPER+${direction}`,
      `CTRL+SHIFT+SUPER+${direction}`, `ALT+SUPER+${direction}`);
  for (let n = 1; n <= 10; n++) {
    const key = `CODE:${n + 9}`;
    required.push(`SUPER+${key}`, `SHIFT+SUPER+${key}`, `ALT+SHIFT+SUPER+${key}`);
    if (n <= 5) required.push(`ALT+SUPER+${key}`);
  }
  for (const mods of ['SUPER', 'ALT+SUPER', 'CTRL+SUPER'])
    for (const key of ['CODE:20', 'CODE:21']) required.push(`${mods}+${key}`, `${mods.replace('SUPER', 'SHIFT+SUPER')}+${key}`);
  for (const key of required) assert.ok(byChord.has(key), 'missing ' + key);
  assert.equal(new Set(required).size, pressBindings.filter(binding => !binding.action.startsWith('/usr/share/mirroros/hardware/')).length, 'every non-hardware chord is in the approved list');
  for (const binding of bindings) assert.ok(binding.description && binding.description !== 'nil', binding.keys);
  assert.match(byChord.get('XF86POWEROFF').options, /locked=true/);
  for (const chord of ['SUPER+I', 'SHIFT+SUPER+I']) assert.doesNotMatch(byChord.get(chord).options, /locked=true/, chord);
  assert.match(byChord.get('SUPER+MOUSE:272').options, /mouse=true/);
});

test('reserved, excluded and retired keys stay unbound', { skip: !lua && 'no Lua interpreter' }, () => {
  const unbound = [
    'SHIFT+SUPER+Q', 'SHIFT+SUPER+E', 'CTRL+SUPER+I', 'ALT+SUPER+L',
    'SHIFT+SUPER+TAB', 'CTRL+SUPER+TAB', 'SUPER+F1', 'SUPER+H',
    'SHIFT+SUPER+N',
    'CTRL+SUPER+CODE:19', 'SUPER+U', 'XF86DISPLAY', 'SUPER+HOME', 'ALT+SUPER+HOME',
    'SHIFT+XF86AUDIOPAUSE', 'SHIFT+XF86AUDIOPLAY', 'XF86EJECT',
    'XF86TOUCHPADTOGGLE', 'XF86TOUCHPADON', 'XF86TOUCHPADOFF', 'XF86KBDBRIGHTNESSUP', 'XF86KBDBRIGHTNESSDOWN', 'XF86KBDLIGHTONOFF',
    'SUPER+GRAVE', 'SHIFT+SUPER+GRAVE',
  ];
  for (const key of unbound) assert.ok(!byChord.has(key), 'unexpected ' + key);
});

test('recording bindings export their actions and stop held pan without launching it from help', { skip: !lua && 'no Lua interpreter' }, () => {
  const checked = load('recording-actions');
  assert.equal(checked.status, 0, checked.stderr);
  for (const [id, key, command] of [
    ['toggle', 'ALT + PRINT', 'mirroros-launch -- reel toggle'],
    ['pause', 'SUPER + ALT + O', 'reel toggle-pause'],
    ['replay-save', 'SUPER + ALT + R', 'mirroros-launch -- reel replay save'],
    ['zoom-in', 'CTRL + ALT + code:21', 'reel zoom-in'],
    ['zoom-out', 'CTRL + ALT + code:20', 'reel zoom-out'],
    ['zoom-reset', 'CTRL + ALT + code:19', 'reel zoom-reset'],
    ['zoom-toggle', 'CTRL + ALT + code:17', 'reel zoom-toggle'],
  ]) {
    const binding = byChord.get(chord(key));
    assert.equal(binding.action, command);
    assert.ok(loaded.registry.split('\n').includes(`recording.${id}\t${key}\t${binding.description}`));
  }
  assert.equal(byChord.get('ALT+CTRL+MOUSE_UP').action, 'reel zoom-in --step 0.15');
  assert.equal(byChord.get('ALT+CTRL+MOUSE_DOWN').action, 'reel zoom-out --step 0.15');
  assert.doesNotMatch(loaded.registry, /^recording\.(pan-|zoom-scroll-)/m);
});

test('window management dispatchers and helper ids match the reviewed actions', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = load('window-actions');
  assert.equal(result.status, 0, result.stderr);
  for (const [id, keys, command] of [
    ['window.close-all', 'CTRL + ALT + DELETE', 'window-close-all'],
    ['window.pop', 'SUPER + O', 'window-pop'],
    ['window.tiled-fullscreen', 'SUPER + CTRL + F', 'window-tiled-fullscreen'],
    ['window.transparency', 'SUPER + BACKSPACE', 'window-transparency'],
    ['desktop.bar', 'SUPER + ALT + SPACE', 'desktop-toggle bar'],
    ['desktop.gaps', 'SUPER + SHIFT + BACKSPACE', 'desktop-toggle gaps'],
    ['desktop.distraction-free', 'SUPER + CTRL + ALT + F', 'desktop-toggle desktop'],
  ]) {
    const binding = byChord.get(chord(keys));
    assert.equal(binding.action, `/usr/share/mirroros/compositor/${command}`);
    assert.ok(loaded.registry.split('\n').includes(`${id}\t${keys}\t${binding.description}`));
  }
  assert.equal(byChord.get(chord('SUPER + D')).description, 'Apps');
  assert.ok(!byChord.has(chord('SUPER + SHIFT + SPACE')), 'former bar chord must stay unbound');
  assert.ok(!loaded.registry.split('\n').some(row => row.startsWith('menu.apps-alt\t')));
  for (const id of ['qconsole.toggle', 'qconsole.move', 'master.orientation', 'scrolling.width-next', 'scrolling.width-prev',
    'scrolling.column-left', 'scrolling.column-right', 'workspace.monitor-prev', 'workspace.monitor-next']) {
    assert.ok(loaded.registry.split('\n').some(row => row.startsWith(`${id}\t`)), id);
  }
});

test('dropdown console seeds only empty creations and refits to its visible monitor', { skip: !lua && 'no Lua interpreter' }, () => {
  execFileSync(lua, ['-e', `
    local events, rules, commands = {}, {}, {}
    local monitor = { scale = 2, width = 3840, height = 2160, transform = 0,
      reserved = { top = 40, bottom = 0, left = 0, right = 0 } }
    local other = { scale = 1, width = 800, height = 1200, transform = 1,
      reserved = { top = 0, bottom = 0, left = 0, right = 0 } }
    local workspace, active, refreshes = nil, monitor, 0
    hl = {
      on = function(name, fn) events[name] = fn end,
      config = function(cfg) assert(cfg.decoration.dim_special == 0.6) end,
      workspace_rule = function(rule) rules[#rules + 1] = rule end,
      get_workspace = function(name) assert(name == 'special:qconsole'); return workspace end,
      get_active_monitor = function() return active end,
      exec_scheduled_prop_refresh_immediately = function() refreshes = refreshes + 1 end,
      exec_cmd = function(command, opts) commands[#commands + 1] = { command, opts.workspace } end,
    }
    dofile(arg[1] .. '/qconsole.lua')
    local function geometry(bottom)
      local rule = rules[#rules]
      assert(rule.workspace == 'special:qconsole' and rule.no_border and rule.gaps_in == 0)
      assert(rule.gaps_out.top == 0 and rule.gaps_out.bottom == bottom)
      assert(rule.gaps_out.left == 0 and rule.gaps_out.right == 0)
    end
    geometry(364)
    events['workspace.created']({ name = 'special:scratchpad', is_empty = true })
    events['workspace.created']({ name = 'special:qconsole', is_empty = false })
    assert(#commands == 0)
    events['workspace.created']({ name = 'special:qconsole', is_empty = true })
    assert(#commands == 1 and commands[1][1] == 'mirroros-launch -- foot tmux new-session -A -s qconsole')
    assert(commands[1][2] == 'special:qconsole silent')
    workspace = { name = 'special:qconsole', visible = true, monitor = monitor }
    active = other
    events['monitor.focused']()
    assert(refreshes == 0)
    geometry(364)
    events['workspace.move_to_monitor'](workspace, other)
    geometry(280)
    assert(refreshes == 1)
  `, '-', provider], { input: '', encoding: 'utf8' });
});

test('current MVP frequent actions have an exported keyboard path', { skip: !lua && 'no Lua interpreter' }, () => {
  const paths = new Map([
    ['Lock the screen', 'session.lock'],
    ...['Log out', 'Suspend', 'Hibernate', 'Reboot or power off'].map(action => [action, 'menu.system']),
    ['Open the application launcher', 'menu.apps'], ['Open a terminal', 'terminal.open'],
    ['Open the browser', 'browser.open'], ['Open a private browser window', 'browser.private'],
    ['Open the file manager', 'files.open'], ['Close the active window', 'window.close'],
    ['Move focus directionally', 'focus.left focus.right focus.up focus.down'],
    ['Move the active window directionally', 'window.swap-left window.swap-right window.swap-up window.swap-down'],
    ['Resize the active window and toggle floating', 'resize.expand-left window.float'],
    ['Toggle fullscreen', 'window.fullscreen'], ['Go to a workspace', 'workspace.1'],
    ['Move the active window to a workspace', 'workspace.move-1'], ['Return to the previous workspace', 'workspace.previous'],
    ['Go to the next or previous workspace', 'workspace.monitor-prev workspace.monitor-next'], ['Pin a window', 'window.pop'],
    ['Toggle grouping or tabbed layout and split orientation', 'group.toggle window.split'],
    ['Move a workspace to another monitor', 'workspace.to-monitor-left'],
    ['Switch the monitor layout between external, mirrored, and laptop only', 'display.laptop display.mirror'],
    ['Toggle the dropdown terminal scratchpad', 'qconsole.toggle'],
    ['Cycle the layout of the current workspace', 'workspace.cycle-layout'],
    ['Promote the focused window to the main position', 'window.promote'],
    ['Toggle a distraction-free desktop (hide the bar and window gaps)', 'desktop.distraction-free'],
    ['Capture a region', 'screenshot.capture'], ['Capture the full screen', 'screenshot.capture'],
    ['Copy and paste in terminal and graphical applications', 'clipboard.copy clipboard.paste'],
    ['Open the clipboard history', 'clipboard.history'],
    ['Dismiss notifications and show their history', 'notifications.dismiss-all notifications.history'],
    ['Set a reminder', 'reminders.set'], ['Raise, lower, and mute the volume', 'audio.raise audio.lower audio.mute'],
    ['Raise and lower the brightness', 'brightness.raise brightness.lower'], ['Play or pause media', 'media.play media.pause'],
    ['Connect to a Wi-Fi network, through the shell or a terminal interface', 'panel.network'],
    ['Connect a Bluetooth device, through the shell or a terminal interface', 'panel.bluetooth'],
    ['Start or reattach a tmux session', 'terminal.tmux'], ['Show the keyboard-shortcut reference', 'help.keybindings'],
  ]);
  const scope = fs.readFileSync(path.join(root, 'docs/mvp-scope.md'), 'utf8')
    .split('## Frequent-action list\n')[1].split('\n## ')[0];
  const exported = new Set(loaded.registry.split('\n').map(row => row.split('\t')[0]));
  for (const [, action] of scope.matchAll(/^- (.+?)(?: \(Story .*\))?$/gm)) {
    assert.ok(paths.has(action), `missing keyboard path: ${action}`);
    for (const id of paths.get(action).split(' ')) assert.ok(exported.has(id), `${action}: ${id}`);
  }
});

test('shell actions call existing IPC functions of the installed shell', { skip: !lua && 'no Lua interpreter' }, () => {
  const ipc = bindings.map(binding => binding.action).filter(action => action.startsWith('qs '));
  assert.ok(ipc.length >= 14);
  const sources = {
    menu: fs.readFileSync(path.join(shell, 'menu/Menu.qml'), 'utf8'),
    notifications: fs.readFileSync(path.join(shell, 'notifications/Service.qml'), 'utf8'),
    wallpaper: fs.readFileSync(path.join(shell, 'services/WallpaperActions.qml'), 'utf8'),
    reminders: fs.readFileSync(path.join(shell, 'shell.qml'), 'utf8'),
    emoji: fs.readFileSync(path.join(shell, 'shell.qml'), 'utf8'),
    theme: fs.readFileSync(path.join(shell, 'shell.qml'), 'utf8'),
  };
  for (const action of ipc) {
    const match = action.match(/^qs ipc -p \/usr\/share\/mirroros\/shell call (menu|notifications|wallpaper|reminders|emoji|theme) (\w+)(?: (\w+))?$/);
    assert.ok(match, action);
    assert.match(sources[match[1]], new RegExp(`function ${match[2]}\\(`), action);
  }
  for (const binding of bindings.filter(b => b.action.startsWith('mirroros-launch ')))
    assert.match(binding.action, /^mirroros-launch -- (foot( |$)|strata$|reel (toggle|replay save)$|\/usr\/share\/mirroros\/screenshot\/(screenshot|color|ocr)$)/);
});

test('the theme picker chord opens the theme IPC and appears in help', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(byChord.get('CTRL+SHIFT+SUPER+SPACE').action, 'qs ipc -p /usr/share/mirroros/shell call theme open');
  assert.match(loaded.registry, /^style\.theme\tSUPER \+ CTRL \+ SHIFT \+ SPACE\tTheme switcher$/m);
});

test('the resource chords open the panel and the single btop window and appear in help', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(byChord.get('CTRL+SUPER+T').action, 'global mirroros:panel.resources');
  assert.equal(byChord.get('SHIFT+SUPER+T').action, '/usr/share/mirroros/compositor/monitor-open');
  assert.match(loaded.registry, /^panel\.resources\tSUPER \+ CTRL \+ T\tResources$/m);
  assert.match(loaded.registry, /^btop\.open\tSUPER \+ SHIFT \+ T\tbtop$/m);
});

test('the emoji picker chord toggles the shell emoji IPC and keeps the world clock chord', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(byChord.get('CTRL+SUPER+E').action, 'qs ipc -p /usr/share/mirroros/shell call emoji toggle');
  assert.equal(byChord.get('CTRL+SUPER+E').description, 'Emojis');
  assert.match(loaded.registry, /^emoji\.picker\tSUPER \+ CTRL \+ E\tEmojis$/m);
  assert.equal(byChord.get('ALT+CTRL+SUPER+E').action, 'global mirroros:panel.worldclock');
});

test('file manager bindings open Strata and the owned working-directory command', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(byChord.get('SHIFT+SUPER+F').action, 'mirroros-launch -- strata');
  assert.equal(byChord.get('SHIFT+SUPER+F').description, 'File manager');
  assert.equal(byChord.get('ALT+SHIFT+SUPER+F').action, '/usr/share/mirroros/files/files-cwd');
  assert.equal(byChord.get('ALT+SHIFT+SUPER+F').description, 'File manager (cwd)');
  assert.match(loaded.registry, /^files\.open\tSUPER \+ SHIFT \+ F\tFile manager$/m);
  assert.match(loaded.registry, /^files\.cwd\tSUPER \+ ALT \+ SHIFT \+ F\tFile manager \(cwd\)$/m);
  assert.ok(!byChord.has('SHIFT+SUPER+N'), 'the remaining Story 4.5 editor chord stays reserved');
});

test('the music chord launches cliamp or focuses its existing window and appears in help', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = load('music-action');
  assert.equal(result.status, 0, result.stderr);
  assert.equal(byChord.get('ALT+SHIFT+SUPER+M').action, 'function');
  assert.match(loaded.registry, /^music\.open\tSUPER \+ SHIFT \+ ALT \+ M\tMusic$/m);
});

test('clipboard bindings export the five approved actions and deliver before personal layers', { skip: !lua && 'no Lua interpreter' }, () => {
  const expected = [
    ['select-all', 'SUPER + A', 'Select all'], ['copy', 'SUPER + C', 'Universal copy'],
    ['paste', 'SUPER + V', 'Universal paste'], ['cut', 'SUPER + X', 'Universal cut'],
    ['history', 'SUPER + CTRL + V', 'Clipboard history'],
  ];
  for (const [id, keys, description] of expected)
    assert.ok(loaded.registry.split('\n').includes(`clipboard.${id}\t${keys}\t${description}`));
  assert.equal(byChord.get('CTRL+SUPER+V').action, 'global mirroros:clipboard');
  const entry = fs.readFileSync(path.join(provider, 'hyprland.lua'), 'utf8');
  assert.ok(entry.indexOf('/hypr/hardware-bindings.lua') < entry.indexOf('/hypr/clipboard-bindings.lua'));
  assert.ok(entry.indexOf('/hypr/clipboard-bindings.lua') < entry.indexOf('/hypr/personal-loader.lua'));
  const apply = fs.readFileSync(path.join(provider, 'apply'), 'utf8');
  assert.ok(apply.includes('cfg_tracked_file "$STEP_DIR/clipboard-bindings.lua" /usr/share/mirroros/hypr/clipboard-bindings.lua 0644'));
  assert.ok(apply.includes('cfg_require cfg_tracked_file_present /usr/share/mirroros/hypr/clipboard-bindings.lua'));
});

test('screenshot bindings register neutral capture and the existing Capture menu route before personal layers', { skip: !lua && 'no Lua interpreter' }, () => {
  for (const keys of ['PRINT', 'ALT+CTRL+SUPER+C']) {
    assert.equal(byChord.get(keys).action, 'mirroros-launch -- /usr/share/mirroros/screenshot/screenshot');
    assert.equal(byChord.get(keys).description, 'Screenshot');
  }
  assert.equal(byChord.get('CTRL+SUPER+C').action, 'qs ipc -p /usr/share/mirroros/shell call menu open capture');
  assert.match(loaded.registry, /^screenshot\.capture\tPRINT\tScreenshot$/m);
  assert.match(loaded.registry, /^menu\.capture\tSUPER \+ CTRL \+ C\tCapture menu$/m);
  for (const [chord, keys, command, description] of [
    ['SUPER+PRINT', 'SUPER + PRINT', 'color', 'Color'],
    ['ALT+SUPER+PRINT', 'SUPER + ALT + PRINT', 'ocr', 'Text'],
  ]) {
    assert.equal(byChord.get(chord).action, `mirroros-launch -- /usr/share/mirroros/screenshot/${command}`);
    assert.equal(byChord.get(chord).description, description);
    assert.ok(loaded.registry.split('\n').includes(`screenshot.${command}\t${keys}\t${description}`));
  }
  assert.ok(!bindings.some(binding => binding.action.includes('/usr/share/mirroros/screenshot/qr')));
  assert.doesNotMatch(loaded.registry, /^screenshot\.qr\t/m);
  const entry = fs.readFileSync(path.join(provider, 'hyprland.lua'), 'utf8');
  assert.ok(entry.indexOf('/hypr/screenshot-bindings.lua') < entry.indexOf('/hypr/personal-loader.lua'));
  const code = fs.readFileSync(path.join(provider, 'omasnap/screenshot-bindings.lua'), 'utf8');
  assert.match(code, /namespace = "\^omasnap\$"/);
  assert.match(code, /no_anim = true/);
  assert.match(code, /animation = "none"/);
  assert.doesNotMatch(code, /no_screen_share/);
});

test('screenshot layer rules disable only capture and menu animations without excluding screen sharing', { skip: !lua && 'no Lua interpreter' }, () => {
  execFileSync(lua, ['-e', `
    local rules = {}
    MirrorOSKeys = { staged = true, bind = function() end }
    hl = {
      dsp = { exec_cmd = function(command) return command end },
      layer_rule = function(rule) rules[#rules + 1] = rule end,
    }
    dofile(${JSON.stringify(path.join(provider, 'omasnap/screenshot-bindings.lua'))})
    assert(#rules == 2)
    local expected = { ['^omasnap$'] = true, ['^mirroros-menu$'] = true }
    for _, rule in ipairs(rules) do
      assert(expected[rule.match.namespace])
      expected[rule.match.namespace] = nil
      assert(rule.no_anim == true and rule.animation == 'none')
      assert(rule.no_screen_share == nil)
      for key in pairs(rule) do
        assert(key == 'match' or key == 'no_anim' or key == 'animation')
      end
      for key in pairs(rule.match) do assert(key == 'namespace') end
    end
    assert(next(expected) == nil)
  `], { encoding: 'utf8' });
});

test('clipboard mapping sends down then a 50 ms deferred up to the focused surface', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = execFileSync(lua, ['-e', `
    local entries, sent, pending, active = {}, {}, nil, nil
    MirrorOSKeys = {
      staged = true,
      bind = function(id, keys, description, dispatcher) entries[id] = dispatcher end,
    }
    hl = {
      dsp = {
        send_key_state = function(args)
          local count = 0
          for _ in pairs(args) do count = count + 1 end
          assert(count == 3 and args.window == nil)
          return args
        end,
        global = function(name) assert(name == 'mirroros:clipboard'); return {} end,
      },
      dispatch = function(args) sent[#sent + 1] = args end,
      get_active_window = function() return active end,
      timer = function(callback, options)
        assert(pending == nil and options.timeout == 50 and options.type == 'oneshot')
        pending = callback
      end,
    }
    dofile(arg[1])
    local function check(id, key, mods)
      sent, pending = {}, nil
      entries['clipboard.' .. id]()
      assert(#sent == 1 and sent[1].state == 'down')
      assert(sent[1].mods == mods and sent[1].key == key)
      assert(type(pending) == 'function')
      pending()
      assert(#sent == 2 and sent[2].state == 'up')
      assert(sent[2].mods == mods and sent[2].key == key)
    end
    for _, scenario in ipairs({ 'panel', 'untagged', 'gui', 'terminal', 'dynamic', 'not-terminal' }) do
      if scenario == 'panel' then active = nil
      elseif scenario == 'untagged' then active = {}
      elseif scenario == 'gui' then active = { tags = { 'browser' } }
      elseif scenario == 'terminal' then active = { tags = { 'terminal' } }
      elseif scenario == 'dynamic' then active = { tags = { 'other', 'terminal*' } }
      else active = { tags = { 'not-terminal', 'terminal**' } } end
      local mods = (scenario == 'terminal' or scenario == 'dynamic') and 'CTRL SHIFT' or 'CTRL'
      check('copy', 'C', mods)
      check('paste', 'V', mods)
      check('cut', 'X', 'CTRL')
      check('select-all', 'A', 'CTRL')
    end
  `, '-', path.join(provider, 'clipboard-bindings.lua')], { input: '', encoding: 'utf8' });
  assert.equal(result, '');
});

test('reminder bindings open the prompt and run the owned reminder command', { skip: !lua && 'no Lua interpreter' }, () => {
  assert.equal(byChord.get('CTRL+SUPER+R').action, 'qs ipc -p /usr/share/mirroros/shell call reminders open');
  assert.equal(byChord.get('CTRL+SUPER+R').description, 'Set reminder');
  assert.equal(byChord.get('ALT+CTRL+SUPER+R').action, '/usr/share/mirroros/reminders/reminder show');
  assert.equal(byChord.get('ALT+CTRL+SUPER+R').description, 'Show reminders');
  assert.equal(byChord.get('CTRL+SHIFT+SUPER+R').action, '/usr/share/mirroros/reminders/reminder clear');
  assert.equal(byChord.get('CTRL+SHIFT+SUPER+R').description, 'Clear reminders');
});

test('layout bindings cycle through the owned keyboard-mode command and stay inactive while locked', { skip: !lua && 'no Lua interpreter' }, () => {
  const command = '/usr/share/mirroros/keyboard/keyboard-mode';
  assert.equal(byChord.get('SUPER+I').action, `${command} next`);
  assert.equal(byChord.get('SHIFT+SUPER+I').action, `${command} prev`);
  for (const chord of ['SUPER+I', 'SHIFT+SUPER+I']) assert.equal(byChord.get(chord).options, '', chord);
  assert.ok(!bindings.some(binding => binding.action.includes('switchxkblayout')));
  assert.match(fs.readFileSync(path.join(root, 'capabilities/system/keyboard/apply'), 'utf8'),
    new RegExp(`keyboard-mode" ${command.replace(/\//g, '\\/')} 0755`));
});

test('global shortcut bindings name shortcuts the shell registers', { skip: !lua && 'no Lua interpreter' }, () => {
  const globals = bindings.map(binding => binding.action).filter(action => action.startsWith('global '));
  // The notification panel global was retired for the Omarchy 4.5 notification shortcuts (9ee9235).
  assert.ok(!globals.includes('global mirroros:panel.notifications'));
  assert.equal(byChord.get('CTRL+SUPER+COMMA').action, 'qs ipc -p /usr/share/mirroros/shell call notifications keyboard');
  for (const name of ['bluetooth', 'network', 'audio', 'display', 'power', 'clock', 'weather', 'worldclock']) assert.ok(globals.includes(`global mirroros:panel.${name}`), name);
  assert.equal(byChord.get('CTRL+SUPER+B').action, 'global mirroros:panel.bluetooth');
  assert.equal(byChord.get('CTRL+SUPER+PRINT').action, 'global mirroros:panel.reel');
  assert.equal(byChord.get('CTRL+SUPER+W').action, 'global mirroros:panel.camera');
  assert.equal(byChord.get('ALT+CTRL+SUPER+D').action, 'global mirroros:panel.clock');
  assert.equal(byChord.get('ALT+CTRL+SUPER+W').action, 'global mirroros:panel.weather');
  assert.equal(byChord.get('ALT+CTRL+SUPER+E').action, 'global mirroros:panel.worldclock');
  const source = fs.readFileSync(path.join(shell, 'shell.qml'), 'utf8');
  const positional = [];
  for (const action of globals) {
    const indexed = action.match(/^global mirroros:panel-at-([1-9])$/);
    if (indexed) {
      positional.push(Number(indexed[1]));
      continue;
    }
    // The clipboard shortcut's shell consumer is delivered by plan 02-38 Task 3.
    if (action === 'global mirroros:clipboard') continue;
    const match = action.match(/^global mirroros:(panel\.[a-z]+)$/);
    assert.ok(match, action);
    assert.match(source, new RegExp(`appid: "mirroros"\\n\\s+name: "${match[1].replace('.', '\\.')}"`), action);
  }
  assert.deepEqual(positional.sort(), [1, 2, 3, 4, 5, 6, 7, 8, 9]);
  assert.match(source, /model: \[1, 2, 3, 4, 5, 6, 7, 8, 9\]\n\s+GlobalShortcut \{\n\s+required property var modelData\n\s+appid: "mirroros"\n\s+name: "panel-at-" \+ modelData/);
});

test('the registry lists launchable entries for the current instance and leaves no temporary file', { skip: !lua && 'no Lua interpreter' }, () => {
  const lines = loaded.registry.trimEnd().split('\n');
  assert.equal(lines[0], '# instance test-instance');
  const rows = lines.slice(1).map(line => line.split('\t'));
  const ids = rows.map(row => row[0]);
  assert.deepEqual(ids, [...ids].sort());
  assert.equal(rows.length, 200);
  for (const row of rows) assert.equal(row.length, 3);
  for (const hidden of ['mouse.move', 'mouse.resize', 'workspace.scroll-next', 'group.scroll-prev', 'display.lid-close', 'display.lid-open']) assert.ok(!ids.includes(hidden));
  assert.ok(ids.includes('help.keybindings') && ids.includes('terminal.open'));
  assert.match(loaded.registry, /^workspace\.cycle-layout\tSUPER \+ L\tCycle current workspace layout$/m);
  assert.match(loaded.registry, /^workspace\.cycle-layout-prev\tSUPER \+ SHIFT \+ L\tCycle current workspace layout backward$/m);
  assert.match(loaded.registry, /^window\.promote\tSUPER \+ M\tPromote focused window \(layout-dependent\)$/m);
  assert.match(loaded.registry, /^qconsole\.toggle\tSUPER \+ code:49\tToggle dropdown terminal console \(key above Tab\)$/m);
  assert.match(loaded.registry, /^qconsole\.move\tSUPER \+ SHIFT \+ code:49\tMove window to dropdown terminal console \(key above Tab\)$/m);
  assert.deepEqual(loaded.leftovers, ['mirroros-keybindings.tsv']);
});

test('Lua sources parse', { skip: !lua && 'no Lua interpreter' }, () => {
  const luac = ['luac5.4', 'luac'].find(name => spawnSync(name, ['-v']).status === 0);
  if (!luac) return;
  execFileSync(luac, ['-p', ...['hyprland.lua', 'defaults.lua', 'personal-loader.lua', 'keyboard.lua', 'layouts.lua', 'monitors.lua', 'shell-bindings.lua', 'window-bindings.lua', 'hardware-bindings.lua', 'clipboard-bindings.lua',
    'omasnap/screenshot-bindings.lua', 'greeter/hyprland.lua'].map(file => path.join(provider, file))]);
});

test('session and greeter reload shared monitor rules and session sets GDK scale', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = execFileSync(lua, ['-e', `
    local original_dofile = dofile
    package.preload['/usr/share/mirroros/hypr/layouts.lua'] = function() return 'us,es' end
    dofile = function(file)
      if file == '/usr/share/mirroros/hypr/monitors.lua' then
        return original_dofile(arg[1] .. '/monitors.lua')
      end
      if file == '/usr/share/mirroros/hypr/defaults.lua' then return original_dofile(arg[1] .. '/defaults.lua') end
      if file == '/usr/share/mirroros/hypr/personal-loader.lua' then return function() end end
      if file == '/usr/share/mirroros/hypr/theme-runtime.lua' then return function() return nil end end
      assert(file == '/usr/share/mirroros/hypr/shell-bindings.lua'
        or file == '/usr/share/mirroros/hypr/window-bindings.lua'
        or file == '/usr/share/mirroros/hypr/hardware-bindings.lua'
        or file == '/usr/share/mirroros/hypr/clipboard-bindings.lua'
        or file == '/usr/share/mirroros/hypr/screenshot-bindings.lua'
        or file == '/usr/share/mirroros/hypr/animations.lua'
        or file == '/usr/share/mirroros/hypr/workspace-layouts.lua'
        or file == '/usr/share/mirroros/hypr/qconsole.lua', file)
    end
    hl = {
      config = function() end, bind = function() end, on = function() end, window_rule = function() end,
      env = function(key, value)
        local expected = { GDK_SCALE = '1', XCURSOR_THEME = 'Adwaita', XCURSOR_SIZE = '24', HYPRCURSOR_SIZE = '24' }
        assert(expected[key] == value)
        if key == 'GDK_SCALE' then print(key) end
      end,
      dsp = { exec_cmd = function() end },
      monitor = function(spec)
        local count = 0
        for _ in pairs(spec) do count = count + 1 end
        assert(count == 4)
        if spec.output:match('^desc:') then
          assert(spec.mode == 'preferred')
          print('desc')
          return
        end
        assert(spec.position == 'auto')
        if spec.output == '' then
          assert(spec.mode == 'preferred' and spec.scale == 1)
          print('default')
        else
          assert(spec.output == 'Virtual-1' and spec.mode == '1920x1080@60' and spec.scale == 1.6)
          print(spec.output)
        end
      end,
    }
    for _, file in ipairs({'hyprland.lua', 'greeter/hyprland.lua'}) do
      for reload = 1, 2 do original_dofile(arg[1] .. '/' .. file) end
    end
  `, '-', provider], { input: '', encoding: 'utf8' });
  assert.deepEqual(result.trim().split('\n'), [
    'GDK_SCALE', 'default', 'desc', 'desc', 'desc', 'Virtual-1', 'GDK_SCALE', 'default', 'desc', 'desc', 'desc', 'Virtual-1',
    'default', 'desc', 'desc', 'desc', 'Virtual-1', 'default', 'desc', 'desc', 'desc', 'Virtual-1',
  ]);
});

test('session defaults disable update news and donation nags on every configuration load', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = execFileSync(lua, ['-e', `
    local original_dofile = dofile
    package.preload['/usr/share/mirroros/hypr/layouts.lua'] = function() return 'us,es' end
    dofile = function() return function() return nil end end
    local deliveries, rules = 0, 0
    hl = {
      env = function() end,
      window_rule = function(rule)
        if rule.name == 'mirroros-terminal' then
          assert(rule.match.class == '^(foot|org\\\\.codeberg\\\\.dnkl\\\\.foot)$')
          assert(rule.tag == '+terminal')
          local count = 0
          for _ in pairs(rule) do count = count + 1 end
          assert(count == 3)
          rules = rules + 1
          return
        end
        if rule.name == 'mirroros-portal-gtk-size' then
          assert(rule.match.class == '^(xdg-desktop-portal-gtk)$')
          assert(rule.size[1] == 875 and rule.size[2] == 600 and rule.float == nil)
          rules = rules + 1
          return
        end
        if rule.name == 'mirroros-about' then
          assert(rule.match.class == '^mirroros-about$')
          assert(rule.float == true and rule.center == true)
          assert(rule.size[1] == 'min(1222, monitor_w-48)' and rule.size[2] == 'min(684, monitor_h-74)')
          rules = rules + 1
          return
        end
        if rule.name == 'mirroros-btop' then
          assert(rule.match.class == '^mirroros-btop$')
          assert(rule.float == true and rule.center == true)
          assert(rule.size[1] == 'min(1200, monitor_w-48)' and rule.size[2] == 'min(750, monitor_h-74)')
          rules = rules + 1
          return
        end
        if rule.name == 'mirroros-camera-preview' then
          assert(rule.match.class == '^mirroros-camera-preview$')
          assert(rule.float == true and rule.pin == true)
          assert(rule.size[1] == 640 and rule.size[2] == 420)
          assert(rule.move[1] == 'monitor_w-window_w-24' and rule.move[2] == 'monitor_h-window_h-24')
          rules = rules + 1
          return
        end
        if rule.name == 'mirroros-foot-opacity' or rule.name == 'mirroros-transparent-opacity' then return end
        assert(rule.name == 'mirroros-portal-dialogs')
        assert(rule.float == true and rule.center == true and rule.size == nil)
        for _, class in ipairs({ 'xdg%-desktop%-portal%-gtk', 'hyprland%-share%-picker', 'io\\\\%.github\\\\%.lgse\\\\%.Strata\\\\%.FileChooser' }) do
          assert(rule.match.class:find(class), class)
        end
        rules = rules + 1
      end,
      config = function(config)
        if config.ecosystem then
          assert(config.ecosystem.no_update_news == true)
          local count = 0
          for _ in pairs(config.ecosystem) do count = count + 1 end
          assert(count == 2)
          assert(config.ecosystem.no_donation_nag == true)
          assert(config.misc.no_update_news == nil)
          deliveries = deliveries + 1
        end
      end,
    }
    for reload = 1, 2 do original_dofile(arg[1]) end
    assert(deliveries == 2)
    assert(rules == 12)
  `, '-', path.join(provider, 'defaults.lua')], { input: '', encoding: 'utf8' });
  assert.equal(result, '');
});

test('the session and greeter layout list starts with the resolved layout without duplicates', { skip: !lua && 'no Lua interpreter' }, () => {
  const order = resolved => execFileSync(lua, ['-e', `package.preload['/usr/share/mirroros/hypr/keyboard.lua'] = function() return '${resolved}' end
    package.path = ''
    package.preload['/usr/share/mirroros/hypr/layouts.lua'] = loadfile(arg[1])
    io.write((require('/usr/share/mirroros/hypr/layouts.lua')))`, '-', path.join(provider, 'layouts.lua')],
  { input: '', encoding: 'utf8' });
  assert.equal(order('es'), 'es,us');
  assert.equal(order('us'), 'us,es');
  assert.equal(order('de'), 'de,us,es');
  for (const file of ['defaults.lua', 'greeter/hyprland.lua'])
    assert.match(fs.readFileSync(path.join(provider, file), 'utf8'), /kb_layout = require\("\/usr\/share\/mirroros\/hypr\/layouts\.lua"\)/);
  const greeter = fs.readFileSync(path.join(provider, 'greeter/hyprland.lua'), 'utf8');
  assert.match(greeter, /hl\.bind\("SUPER \+ I", hl\.dsp\.exec_cmd\(indicator \.\. " next"\)\)/);
  assert.match(greeter, /hl\.bind\("SUPER \+ SHIFT \+ I", hl\.dsp\.exec_cmd\(indicator \.\. " prev"\)\)/);
  assert.match(greeter, /hl\.on\("hyprland\.start", function\(\)\n    hl\.exec_cmd\(indicator \.\. " current"\)\nend\)/);
});

test('the greeter keeps one output, the laptop panel unless its lid is closed', { skip: !lua && 'no Lua interpreter' }, () => {
  const result = execFileSync(lua, ['-e', `
    package.preload['/usr/share/mirroros/hypr/layouts.lua'] = function() return 'us,es' end
    local greeter, load_file = arg[1], dofile
    dofile = function(file) assert(file == '/usr/share/mirroros/hypr/monitors.lua') end
    local lid, monitors, handlers, binds
    io.popen = function(command)
      assert(command == '/usr/share/mirroros/hardware/lid-closed 2>/dev/null && echo closed')
      return { read = function() return lid == 'closed' and 'closed' or nil end, close = function() end }
    end
    local function on()
      local names = {}
      for _, m in ipairs(monitors) do if m.enabled then names[#names + 1] = m.name .. '@' .. m.scale end end
      return table.concat(names, ' ')
    end
    local function fire(event) for _, handler in ipairs(handlers[event] or {}) do handler() end end
    local function start(state, list)
      lid, monitors, handlers, binds = state, list, {}, {}
      hl = {
        config = function() end, exec_cmd = function() end, dsp = { exec_cmd = function() end },
        bind = function(key, action) binds[key] = action end,
        on = function(event, handler) handlers[event] = handlers[event] or {}; table.insert(handlers[event], handler) end,
        get_monitors = function(options)
          assert(options.all == true)
          local copy = {}
          for i, m in ipairs(monitors) do copy[i] = { name = m.name, enabled = m.enabled, scale = m.enabled and m.scale or 0 } end
          return copy
        end,
        monitor = function(spec)
          for _, m in ipairs(monitors) do
            if m.name == spec.output then
              m.enabled = not spec.disabled
              if m.enabled then
                assert(spec.mode == 'preferred' and spec.position == 'auto')
                m.scale = spec.scale
                fire('monitor.added')
              end
            end
          end
          assert(on() ~= '', 'every output is off')
        end,
      }
      load_file(greeter)
      fire('hyprland.start')
    end
    local function output(name, scale) return { name = name, enabled = true, scale = scale } end
    local function report(label) print(label .. ': ' .. on()) end

    start('open', { output('DP-1', 1.25), output('eDP-1', 2) }); report('open')
    lid = 'closed'; binds['switch:on:Lid Switch'](); report('lid closes')
    lid = 'open'; binds['switch:off:Lid Switch'](); report('lid opens')
    table.remove(monitors, 1); fire('monitor.removed'); report('external removed')
    table.insert(monitors, output('HDMI-A-1', 1)); fire('monitor.added'); report('external added')
    lid = 'closed'; binds['switch:on:Lid Switch']()
    monitors = { monitors[1], output('FALLBACK', 1) }; fire('monitor.removed'); report('external removed, lid closed')
    start('closed', { output('eDP-1', 2), output('DP-1', 1.25) }); report('starts closed')
    start('closed', { output('eDP-1', 2) }); report('closed without external')
    start('open', { output('Virtual-1', 1.6) }); report('no panel')
    start('open', { output('DP-1', 1), output('DP-2', 1) }); report('two externals')
  `, '-', path.join(provider, 'greeter/hyprland.lua')], { input: '', encoding: 'utf8' });
  assert.deepEqual(result.trim().split('\n'), [
    'open: eDP-1@2',
    'lid closes: DP-1@1.25',
    'lid opens: eDP-1@2',
    'external removed: eDP-1@2',
    'external added: eDP-1@2',
    'external removed, lid closed: eDP-1@2 FALLBACK@1',
    'starts closed: DP-1@1.25',
    'closed without external: eDP-1@2',
    'no panel: Virtual-1@1.6',
    'two externals: DP-1@1',
  ]);
});
