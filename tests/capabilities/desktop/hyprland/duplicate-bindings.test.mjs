// Verify duplicate chord parsing without starting a compositor. This does not test dispatch.
import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const hyprland = '/usr/bin/Hyprland';

test('screenshot registry rejects duplicate capture chords', () => {
  const provider = new URL('../../../../capabilities/desktop/compositor/providers/hyprland/', import.meta.url).pathname;
  for (const keys of ['PRINT', 'ALT + CTRL + SUPER + C', 'CTRL + SUPER + C', 'SUPER + PRINT', 'CTRL + SUPER + PRINT']) {
    const result = spawnSync('lua', ['-e', `
      hl = { dsp = { exec_cmd = function() return {} end, global = function() return {} end },
        bind = function() end, layer_rule = function() end }
      MirrorOSStageBindings = true
      dofile(arg[1] .. '/shell-bindings.lua')
      dofile(arg[1] .. '/omasnap/screenshot-bindings.lua')
      assert(not pcall(MirrorOSKeys.bind, 'personal.duplicate', arg[2], 'Duplicate', {}))
    `, '-', provider, keys], { encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
  }
});

test('browser launch chords are registered and reject duplicates', () => {
  const provider = new URL('../../../../capabilities/desktop/compositor/providers/hyprland/', import.meta.url).pathname;
  const result = spawnSync('lua', ['-e', `
    local function noop() return {} end
    local dsp = setmetatable({ exec_cmd = function(cmd) return { command = cmd } end }, {
      __index = function() return setmetatable({}, { __index = function() return noop end, __call = noop }) end
    })
    hl = { dsp = dsp, bind = noop, layer_rule = noop }
    MirrorOSStageBindings = true
    dofile(arg[1] .. '/shell-bindings.lua')
    dofile(arg[1] .. '/window-bindings.lua')
    local launcher = '/usr/share/mirroros/browser/browser-open'
    for _, binding in ipairs({
      { 'browser.open', 'SUPER + SHIFT + B', launcher },
      { 'browser.open-return', 'SUPER + SHIFT + RETURN', launcher },
      { 'browser.private', 'SUPER + SHIFT + ALT + B', launcher .. ' --private' },
    }) do
      local entry = assert(MirrorOSKeys.entries[binding[1]])
      assert(entry.keys == binding[2] and entry.dispatcher.command == binding[3])
      assert(not pcall(MirrorOSKeys.bind, 'personal.duplicate', binding[2], 'Duplicate', {}))
    end
  `, '-', provider], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
});

test('console chords reject duplicate ids and normalized chords', () => {
  const provider = new URL('../../../../capabilities/desktop/compositor/providers/hyprland/', import.meta.url).pathname;
  const result = spawnSync('lua', ['-e', `
    local function noop() return {} end
    local dsp = setmetatable({}, {
      __index = function() return setmetatable({}, { __index = function() return noop end, __call = noop }) end
    })
    hl = { dsp = dsp, bind = noop }
    MirrorOSStageBindings = true
    dofile(arg[1] .. '/shell-bindings.lua')
    dofile(arg[1] .. '/window-bindings.lua')
    for _, keys in ipairs({ 'super + code:49', 'SHIFT + SUPER + code:49' }) do
      local ok, err = pcall(MirrorOSKeys.bind, 'personal.console', keys, 'Duplicate', {})
      assert(not ok and err:find('repeated chord', 1, true), err)
    end
    local ok, err = pcall(MirrorOSKeys.bind, 'qconsole.toggle', 'SUPER + F12', 'Duplicate', {})
    assert(not ok and err:find('repeated binding id', 1, true), err)
  `, '-', provider], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
});

test('Hyprland verifier accepts duplicate clipboard chords', { skip: !existsSync(hyprland) }, (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'mirroros-hypr-duplicate-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const home = join(dir, 'home');
  const runtime = join(dir, 'runtime');
  mkdirSync(home, { mode: 0o700 });
  mkdirSync(runtime, { mode: 0o700 });
  const config = join(dir, 'hyprland.lua');
  writeFileSync(config, 'hl.bind("SUPER + C", hl.dsp.exec_cmd("true"), { description = "Universal copy" })\n' +
    'hl.bind("SUPER + C", hl.dsp.exec_cmd("false"), { description = "Personal copy" })\n');
  const result = spawnSync(hyprland, ['--verify-config', '--config', config], {
    cwd: dir,
    env: { HOME: home, USER: process.env.USER || 'test', PATH: '/usr/bin:/bin', XDG_RUNTIME_DIR: runtime,
      XDG_CONFIG_HOME: join(home, '.config'), XDG_CACHE_HOME: join(home, '.cache') },
    encoding: 'utf8', timeout: 10000,
  });
  const output = (result.stdout || '') + (result.stderr || '');
  assert.equal(result.status, 0, output);
  assert.match(output, /config ok/);
});
