// Power panel: the adapted v4.5.0 model and the MirrorOS adaptation points in Power.qml.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const module = { exports: {} };
vm.runInNewContext(readFileSync(new URL('panels/power/Model.js', shell), 'utf8'), { module });
const Model = module.exports;
const power = readFileSync(new URL('bar/widgets/Power.qml', shell), 'utf8');

function body(name) {
  const match = power.match(new RegExp(`  function ${name}\\([^)]*\\) \\{([\\s\\S]*?)\\n  \\}`));
  assert.ok(match, `${name} must remain testable`);
  return match[1];
}

function fn(name, params, context) {
  return vm.runInNewContext(`(function(${params}) {${body(name)}})`, context);
}

const states = { Charging: 1, Discharging: 2, FullyCharged: 4, PendingCharge: 5 };

test('battery-status key-value output gains the upstream units and a formatted time', () => {
  const raw = 'percentage\t87\nstate\tdischarging\nrate\t7.4\nsize\t57\ncycles\t112\nthreshold\t75-80\ntime\t135\n';
  const info = Model.withUnits(Model.parseKeyValue(raw));
  assert.deepEqual({ ...info }, { percentage: '87%', state: 'discharging', rate: '7.4W', size: '57Wh', cycles: '112',
    threshold: '75-80%', time: '2h 15m' });
  assert.equal(Model.localizeReading(info.rate), '7.4W');
});

test('holding state and a single threshold are kept; missing keys stay missing', () => {
  const info = Model.withUnits(Model.parseKeyValue('percentage\t95\nstate\tholding\nrate\t0\nthreshold\t95\n'));
  assert.equal(info.state, 'holding');
  assert.equal(info.threshold, '95%');
  assert.equal(info.time, undefined);
  assert.equal(info.cycles, undefined);
  assert.deepEqual({ ...Model.withUnits(Model.parseKeyValue('')) }, {});
});

test('durations follow the v4.5.0 English battery.duration forms', () => {
  assert.equal(Model.formatDuration('45'), '45m');
  assert.equal(Model.formatDuration('120'), '2h');
  assert.equal(Model.formatDuration('61'), '1h 1m');
  for (const empty of ['', '0', '-3', 'x', undefined, null]) assert.equal(Model.formatDuration(empty), '', String(empty));
});

test('charge threshold detection marks holding on AC below full', () => {
  const device = { isPresent: true, percentage: 0.8, state: states.PendingCharge };
  assert.equal(Model.chargeThresholdActive(device, false, states), true);
  assert.equal(Model.chargeThresholdActive(device, true, states), false);
  assert.equal(Model.chargeThresholdActive({ ...device, state: states.FullyCharged, percentage: 1 }, false, states), false);
  assert.equal(Model.modeLabel({ ...device, state: states.FullyCharged }, false, states), 'Threshold');
});

test('a discharging battery is shown on battery even when UPower still reports AC', () => {
  const device = { isPresent: true, percentage: 0.97, state: states.Discharging };
  assert.equal(Model.discharging(device, false, states), true);
  assert.equal(Model.modeLabel(device, Model.discharging(device, false, states), states), 'On battery');
  assert.equal(Model.discharging({ ...device, state: states.Charging }, true, states), true);
  for (const state of [states.Charging, states.FullyCharged, states.PendingCharge])
    assert.equal(Model.discharging({ ...device, state }, false, states), false);
  assert.equal(Model.discharging({ ...device, isPresent: false }, true, states), false);
  assert.equal(Model.discharging(null, true, states), false);
  assert.match(power, /return Model\.discharging\(device, UPower\.onBattery, upowerStates\(\)\)/);
  assert.match(power, /d\.isPresent && !root\.discharging && !root\.batteryFlowIdle/);
});

test('profile labels and keyboard selection over the native profile list', () => {
  const profiles = ['power-saver', 'balanced', 'performance'];
  assert.deepEqual(profiles.map(p => Model.profileLabel(p)), ['Power-saver', 'Balanced', 'Performance']);
  assert.equal(Model.selectProfileIndex(0, -1, profiles), 0);
  assert.equal(Model.selectProfileIndex(1, 1, profiles), 2);
  assert.equal(Model.selectProfileIndex(2, 1, profiles), 2);
  assert.match(power, /if \(PowerProfiles\.hasPerformanceProfile\) list\.push\("performance"\)/);
});

test('a profile is written per power source through power-profile and repeats are ignored while pending', () => {
  const proc = { running: false, command: null };
  const root = { powerProfileCommand: '/usr/share/mirroros/hardware/power-profile', pendingProfile: '' };
  const UPower = { onBattery: true };
  const context = { root, UPower, actionProc: proc, pendingProfile: '' };
  Object.defineProperty(context, 'pendingProfile', { get: () => root.pendingProfile, set: v => { root.pendingProfile = v } });
  Object.defineProperty(context, 'powerProfileCommand', { get: () => root.powerProfileCommand });
  const setProfile = fn('setProfile', 'profile', context);
  setProfile('power-saver');
  assert.deepEqual([...proc.command], ['/usr/share/mirroros/hardware/power-profile', 'set', 'battery', 'power-saver']);
  assert.equal(root.pendingProfile, 'power-saver');
  setProfile('performance');
  assert.deepEqual([...proc.command], ['/usr/share/mirroros/hardware/power-profile', 'set', 'battery', 'power-saver']);
  root.pendingProfile = '';
  proc.running = false;
  UPower.onBattery = false;
  setProfile('balanced');
  assert.deepEqual([...proc.command], ['/usr/share/mirroros/hardware/power-profile', 'set', 'ac', 'balanced']);
});

test('both bar buttons toggle the power panel without changing the percentage setting', () => {
  const match = power.match(/onPressed: function\(b\) \{([\s\S]*?)\n    \}/);
  assert.ok(match);
  const root = {
    unavailable: false, inventoryUnknown: false, batteryPresent: true, opened: false,
    showPercentage: false,
    toggle() { this.opened = !this.opened },
    togglePercentage() { this.showPercentage = !this.showPercentage },
  };
  const Qt = { LeftButton: 1, RightButton: 2 };
  const press = vm.runInNewContext(`(function(b) {${match[1]}})`, { root, Qt });
  for (const button of [Qt.LeftButton, Qt.RightButton]) {
    press(button);
    assert.equal(root.opened, true);
    press(button);
    assert.equal(root.opened, false);
    assert.equal(root.showPercentage, false);
    for (const [key, value] of [['unavailable', true], ['inventoryUnknown', true], ['batteryPresent', false]]) {
      const previous = root[key];
      root[key] = value;
      press(button);
      assert.equal(root.opened, false, key);
      root[key] = previous;
    }
  }
});

test('battery details come from battery-status; no system statistics or Omarchy helpers remain', () => {
  assert.match(power, /batteryStatusCommand: "\/usr\/share\/mirroros\/hardware\/battery-status"/);
  const code = power.replace(/^\s*\/\/.*$/gm, '');
  for (const absent of [/omarchy-/, /system-stats/, /systemProc/, /ShellIpc/, /manageIpc: true/])
    assert.doesNotMatch(code, absent);
  assert.match(body('refresh'), /batteryProc/);
});

const limited = { percentage: '79%', state: 'holding', limit_supported: '1', limit_state: 'on', limit_end: '80' };

test('the limit is reached only near it and drains only with the charger', () => {
  assert.equal(Model.limitStatus(limited, false, false), 'reached');
  assert.equal(Model.limitStatus({ ...limited, percentage: '78%' }, false, false), 'reached');
  // Plugged in between the two thresholds, the battery rests without having reached the limit.
  assert.equal(Model.limitStatus({ ...limited, percentage: '74%' }, false, false), '');
  assert.equal(Model.limitStatus(limited, true, true), '');
  const draining = { ...limited, percentage: '91%', state: 'draining' };
  assert.equal(Model.limitStatus(draining, true, false), 'draining');
  assert.equal(Model.limitStatus(draining, true, true), '');
  for (const limit_state of ['off', 'once', undefined])
    assert.equal(Model.limitStatus({ ...limited, limit_state }, false, false), '', String(limit_state));
  assert.equal(Model.limitStatus({}, false, false), '');
});

test('the warning needs 5 minutes of charging at 3 points or more above an active limit', () => {
  const now = 10000;
  const info = { ...limited, percentage: '84%', state: 'charging' };
  const points = [{ time: now - 600, value: 82, state: 1 }, { time: now - 300, value: 83, state: 1 }, { time: now - 60, value: 84, state: 1 }];
  assert.equal(Model.overLimit(info, true, points, now), true);
  assert.equal(Model.overLimit(info, true, points, now - 1), false);
  assert.equal(Model.overLimit(info, false, points, now), false);
  assert.equal(Model.overLimit({ ...info, percentage: '82%' }, true, points, now), false);
  assert.equal(Model.overLimit({ ...info, limit_state: 'once' }, true, points, now), false);
  assert.equal(Model.overLimit(info, true, [], now), false);
  // A discharge in between starts a new episode.
  const interrupted = [points[0], { time: now - 400, value: 85, state: 2 }, points[2]];
  assert.equal(Model.overLimit(info, true, interrupted, now), false);
});

test('UPower history drops unknown readings and leaves hours without data empty', () => {
  const now = 100 * 3600 + 1800;
  const row = (time, value, state) => [time, value, state];
  const raw = JSON.stringify({ type: 'a(udu)', data: [[row(now - 60, 79, 1), row(now - 120, 0, 0), row(now - 900, 75, 1),
    row(now - 2 * 3600, 64, 2), row(now - 2 * 3600 - 60, 0, 0), row(now - 30 * 3600, 50, 2)]] });
  const points = Model.parseHistory(raw);
  assert.deepEqual(Array.from(points, point => point.value), [50, 64, 75, 79]);
  const hours = Model.hourlyHistory(points, now);
  assert.equal(hours.length, 24);
  assert.equal(hours[23].time, 100 * 3600);
  assert.equal(hours[23].value, 79);
  assert.equal(hours[22].value, null);
  assert.equal(hours[21].value, 64);
  assert.equal(Array.from(hours).filter(hour => hour.value !== null).length, 2);
  for (const bad of ['', 'x', '{}', 'null']) assert.equal(Model.parseHistory(bad), null, bad);
  assert.equal(Model.parseHistory('{"data":[[]]}').length, 0);
  assert.equal(Model.historyPath('BAT0'), '/org/freedesktop/UPower/devices/battery_BAT0');
  for (const bad of ['', undefined, 'a-b', '../x']) assert.equal(Model.historyPath(bad), '', String(bad));
});

test('health and sleep drain keep small values and never invent a zero', () => {
  assert.equal(Model.withUnits({ health: '82' }).health, '82%');
  const info = { suspend_w: '0.412', suspend_duration: '5400', hibernate_w: '0.019', hibernate_duration: '33602' };
  assert.equal(Model.sleepReading(info, 'suspend'), '0.4W · 1h 30m');
  assert.equal(Model.localizeReading(Model.sleepReading(info, 'hibernate')), '0.019W · 9h 20m');
  assert.equal(Model.sleepReading({ suspend_w: '0.000', suspend_duration: '600' }, 'suspend'), '<0.001W · 10m');
  for (const missing of [{}, null, { suspend_w: '0.4' }, { suspend_w: '', suspend_duration: '600' }])
    assert.equal(Model.sleepReading(missing, 'suspend'), '');
});

test('up and down visit only the controls that are shown', () => {
  const sections = info => [...Model.cursorSections(info)];
  assert.deepEqual(sections(limited), ['limit', 'once', 'profiles']);
  assert.deepEqual(sections({ ...limited, limit_state: 'once' }), ['limit', 'once', 'profiles']);
  assert.deepEqual(sections({ ...limited, limit_state: 'off' }), ['limit', 'profiles']);
  assert.deepEqual(sections({ ...limited, limit_supported: '0' }), ['profiles']);
  assert.deepEqual(sections({}), ['profiles']);
  assert.equal(Model.moveSection('profiles', -1, sections(limited)), 'once');
  assert.equal(Model.moveSection('limit', -1, sections(limited)), 'limit');
  assert.equal(Model.moveSection('profiles', 1, sections(limited)), 'profiles');
  assert.equal(Model.cursorSection('once', ['limit', 'profiles']), 'limit');
  assert.equal(Model.cursorSection('once', ['profiles']), 'profiles');
});

test('the switches run battery-limit once at a time from the state the kernel reports', () => {
  const run = (name, limit_state) => {
    const actions = [];
    fn(name, '', { batteryInfo: { limit_state }, setLimit: action => actions.push(action) })();
    return actions;
  };
  assert.deepEqual(run('toggleLimit', 'on'), ['off']);
  assert.deepEqual(run('toggleLimit', 'off'), ['on']);
  assert.deepEqual(run('toggleLimit', 'once'), ['on']);
  assert.deepEqual(run('toggleFullOnce', 'on'), ['once']);
  assert.deepEqual(run('toggleFullOnce', 'once'), ['on']);

  const context = { limitProc: { running: false, command: null }, pendingLimit: '', limitFailed: true,
    batteryLimitCommand: '/usr/share/mirroros/hardware/battery-limit' };
  const setLimit = fn('setLimit', 'action', context);
  setLimit('once');
  assert.deepEqual([...context.limitProc.command], ['/usr/share/mirroros/hardware/battery-limit', 'once']);
  assert.equal(context.limitFailed, false);
  setLimit('off');
  assert.equal(context.limitProc.command[1], 'once');
  assert.match(power, /root\.limitFailed = !succeeded/);
  assert.match(power, /checked: root\.batteryInfo\.limit_state === "on"/);
});

test('history is read only while the panel is open', () => {
  assert.match(power, /interval: 60000; running: root\.opened; repeat: true; onTriggered: root\.refreshHistory\(\)/);
  assert.equal(power.match(/refreshHistory\(\)/g).length, 3);
});
