// Readings, histories, alerts and thresholds of the resource panel (ADR 0054).
// Usage: node --test tests/capabilities/desktop/shell/resources-panel-model.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import vm from 'node:vm';

const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const model = vm.createContext({});
vm.runInContext(readFileSync(new URL('panels/resources/Model.js', shell), 'utf8'), model);
const plain = value => JSON.parse(JSON.stringify(value));

// Runs the discovery script over a disposable /sys tree of { relative path: content }.
function discover(t, files) {
  const sys = mkdtempSync(path.join(tmpdir(), 'mirroros-resources-'));
  t.after(() => rmSync(sys, { recursive: true, force: true }));
  for (const [name, content] of Object.entries(files)) {
    mkdirSync(path.dirname(path.join(sys, name)), { recursive: true });
    writeFileSync(path.join(sys, name), `${content}\n`);
  }
  const result = spawnSync('bash', ['-c', model.DISCOVER, 'discover', sys], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stderr, '');
  const found = plain(model.discovery(result.stdout));
  for (const key of Object.keys(found.paths)) found.paths[key] = path.relative(sys, found.paths[key]);
  return found;
}
const topology = (cpu, pkg, core) => ({
  [`devices/system/cpu/cpu${cpu}/topology/physical_package_id`]: pkg,
  [`devices/system/cpu/cpu${cpu}/topology/core_id`]: core,
});

test('AMD: sensors are found by name, whatever their number', t => {
  const found = discover(t, {
    ...topology(0, 0, 0), ...topology(1, 0, 0), ...topology(10, 0, 5),
    'class/hwmon/hwmon0/name': 'acpitz', 'class/hwmon/hwmon0/temp1_input': 1,
    'class/hwmon/hwmon9/name': 'k10temp', 'class/hwmon/hwmon9/temp1_input': 2,
    'class/drm/card1/device/gpu_busy_percent': 3,
    'class/drm/card1/device/hwmon/hwmon5/temp1_input': 4,
    'class/drm/card1/device/hwmon/hwmon5/power1_average': 5,
  });
  assert.deepEqual(found.topology, { 0: '0:0', 1: '0:0', 10: '0:5' });
  assert.deepEqual(found.paths, {
    temperature: 'class/hwmon/hwmon9/temp1_input',
    gpuUsage: 'class/drm/card1/device/gpu_busy_percent',
    gpuVram: 'class/drm/card1/device/mem_info_vram_used',
    gpuShared: 'class/drm/card1/device/mem_info_gtt_used',
    gpuTemperature: 'class/drm/card1/device/hwmon/hwmon5/temp1_input',
    gpuPower: 'class/drm/card1/device/hwmon/hwmon5/power1_average',
  });
});

test('Intel: coretemp is used and a GPU without gpu_busy_percent is not reported', t => {
  const found = discover(t, {
    ...topology(0, 0, 0),
    'class/hwmon/hwmon2/name': 'coretemp', 'class/hwmon/hwmon2/temp1_input': 1,
    'class/drm/card0/device/vendor': '0x8086',
  });
  assert.deepEqual(found.paths, { temperature: 'class/hwmon/hwmon2/temp1_input' });
});

test('no sensors, as in the reference VM, still succeeds', t => {
  assert.deepEqual(discover(t, { 'class/hwmon/hwmon0/name': 'k10temp' }), { topology: {}, paths: {} });
});

const stat = (...rows) => model.parseStat(rows.map(([name, busy, idle]) => `${name} ${busy} 0 0 ${idle} 0 0 0 0 999 0`).join('\n') + '\nintr 1\n');

test('CPU usage comes from two passes and ignores guest time', () => {
  const before = stat(['cpu ', 100, 100], ['cpu0', 50, 50], ['cpu1', 50, 50]);
  const after = stat(['cpu ', 150, 150], ['cpu0', 90, 60], ['cpu1', 60, 90]);
  assert.deepEqual(plain(model.cpuUsage(before, after)), { total: 50, threads: [{ id: 0, value: 80 }, { id: 1, value: 20 }] });
  assert.equal(model.cpuUsage(null, after), null);
  assert.equal(model.cpuUsage(after, after), null);
  assert.equal(model.parseStat(''), null);
});

test('a physical core takes its busiest thread', () => {
  const threads = [{ id: 0, value: 10 }, { id: 1, value: 70 }, { id: 2, value: null }, { id: 3, value: 5 }, { id: 4, value: null }];
  assert.deepEqual(plain(model.physicalCores(threads, { 0: '0:0', 1: '0:0', 2: '0:1', 3: '0:1' })),
    [{ id: '0:0', value: 70 }, { id: '0:1', value: 5 }, { id: 'cpu4', value: null }]);
});

test('CPU hotplug: a new thread has no value yet and asks for its topology', () => {
  const before = stat(['cpu ', 100, 100], ['cpu0', 50, 50], ['cpu2', 50, 50]);
  const after = stat(['cpu ', 150, 150], ['cpu0', 75, 75], ['cpu3', 500, 0]);
  assert.deepEqual(plain(model.cpuUsage(before, after).threads), [{ id: 0, value: 50 }, { id: 3, value: null }]);
  assert.equal(model.topologyCovers(after, { 0: '0:0', 2: '0:1' }), false);
  assert.equal(model.topologyCovers(before, { 0: '0:0', 2: '0:1', 3: '0:1' }), true);
});

test('memory and swap, with missing values as null', () => {
  const text = 'MemTotal: 1000 kB\nMemAvailable: 250 kB\nSwapTotal: 400 kB\nSwapFree: 300 kB\n';
  assert.deepEqual(plain(model.parseMemory(text)), {
    memory: { used: 750 * 1024, total: 1000 * 1024, percent: 75 },
    swap: { used: 100 * 1024, total: 400 * 1024, percent: 25 },
  });
  assert.equal(model.parseMemory('MemTotal: 1000 kB\nMemAvailable: 1 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n').swap, null);
  assert.deepEqual(plain(model.parseMemory('')), { memory: null, swap: null });
});

test('only disk-backed swap counts', () => {
  const head = 'Filename\t\t\t\tType\t\tSize\t\tUsed\t\tPriority\n';
  const zram = '/dev/zram0                              partition\t15562748\t478424\t\t100\n';
  assert.equal(model.diskSwap(head + zram), 0);
  assert.equal(model.diskSwap(`${head}${zram}/swap/swapfile                          file\t\t15728636\t307200\t\t0\n`), 300);
  assert.equal(model.diskSwap(head), 0);
  assert.equal(model.diskSwap(''), null);
});

test('disk, frequency, sensors and GPU', () => {
  assert.deepEqual(plain(model.parseDisk('   Used  Avail\n   300   100\n')), { used: 300, total: 400, percent: 75 });
  assert.equal(model.parseDisk('Used Avail\n'), null);
  assert.equal(model.frequency('cpu MHz\t\t: 1000.000\nmodel name : x\ncpu MHz\t\t: 3000.000\n'), 2);
  assert.equal(model.frequency(''), null);
  assert.equal(model.scaled('47125\n', 1000), 47.125);
  assert.equal(model.scaled('', 1000), null);
  assert.deepEqual(plain(model.gpu({ usage: '6\n', vram: '300', shared: '200', temperature: '42000', power: '7500000' })),
    { usage: 6, memory: 500, temperature: 42, power: 7.5 });
  assert.deepEqual(plain(model.gpu({ usage: '0', vram: '300', shared: '', temperature: '', power: '' })),
    { usage: 0, memory: null, temperature: null, power: null });
  assert.equal(model.gpu({ usage: '' }), null);
});

test('processes are ordered by CPU between passes or by memory', () => {
  const before = model.parseProcesses('total\t1000\n1\t5\t100\t10\tinit\n2\t6\t100\t30\ta (b) c\n3\t7\t900\t20\told\n');
  const after = model.parseProcesses('total\t1200\n1\t5\t110\t10\tinit\n2\t6\t150\t30\ta (b) c\n3\t99\t950\t20\treused\n');
  assert.deepEqual(plain(model.topProcesses(before, after, 'cpu', 5)), [
    { pid: 2, name: 'a (b) c', memory: 30, cpu: 25 }, { pid: 1, name: 'init', memory: 10, cpu: 5 },
  ]);
  assert.deepEqual(plain(model.topProcesses(null, after, 'memory', 2).map(row => row.name)), ['a (b) c', 'reused']);
  assert.equal(model.topProcesses(null, after, 'cpu', 5).length, 0);
  assert.equal(model.parseProcesses(''), null);
});

test('histories keep the last 30 samples', () => {
  let history = [];
  for (let i = 0; i < 40; i++) history = model.push(history, i);
  assert.equal(history.length, 30);
  assert.deepEqual([history[0], history[29]], [10, 39]);
});

// Feeds [time, value] pairs and returns the active flag after each one.
function run(name, threshold, samples) {
  let state = null;
  return samples.map(([now, value]) => (state = model.nextAlert(name, state, value, threshold, now)).active);
}

test('sustained alerts need ten uninterrupted seconds over the threshold', () => {
  for (const name of ['cpu', 'temperature', 'memory']) {
    assert.deepEqual(run(name, 90, [[0, 90], [2000, 95], [9999, 95], [10000, 95]]), [false, false, false, true], name);
    assert.deepEqual(run(name, 90, [[0, 95], [8000, 89.9], [10000, 95], [18000, 95], [20000, 95]]),
      [false, false, false, false, true], `${name} restarts`);
    assert.deepEqual(run(name, 90, [[0, 95], [5000, null], [10000, 95]]), [false, false, false], `${name} unreadable`);
  }
});

test('alerts clear five points below, or five percent for swap', () => {
  assert.deepEqual(run('cpu', 90, [[0, 95], [10000, 95], [12000, 85.1], [14000, 85], [16000, 90]]),
    [false, true, true, false, false]);
  assert.deepEqual(run('disk', 90, [[0, 89.9], [1, 90], [2, 86], [3, 85]]), [false, true, true, false]);
  assert.deepEqual(run('swap', 256, [[0, 256], [1, 256.1], [2, 244], [3, 243]]), [false, true, true, false]);
  assert.deepEqual(run('disk', 90, [[0, 95], [1, null]]), [true, false]);
  assert.deepEqual(run('disk', 'off', [[0, 100]]), [false]);
});

test('a changed threshold applies at once', () => {
  const active = { active: true, since: 0, threshold: 90 };
  assert.equal(model.nextAlert('cpu', active, 93, 95, 1).active, false);
  assert.equal(model.nextAlert('cpu', active, 93, 85, 1).active, true);
  assert.equal(model.nextAlert('cpu', active, 93, 'off', 1).active, false);
});

test('all alerts advance together', () => {
  const limits = model.thresholds({});
  const states = model.nextAlerts({}, { cpu: null, temperature: null, memory: 50, swap: 300, disk: 95 }, limits, 0);
  assert.deepEqual(Object.keys(states).filter(name => states[name].active), ['swap', 'disk']);
});

test('invalid thresholds fall back one by one', () => {
  const standard = { cpu: 90, temperature: 90, memory: 90, swap: 256, disk: 90 };
  assert.deepEqual(plain(model.thresholds(undefined)), standard);
  assert.deepEqual(plain(model.thresholds({ cpuAlert: 87, temperatureAlert: '80', memoryAlert: 0, swapAlert: 'off', diskAlert: null })),
    { ...standard, cpu: 87, swap: 'off' });
  assert.deepEqual(plain(model.thresholds({ cpuAlert: 96, swapAlert: 4096, diskAlert: false })), standard);
});

test('thresholds step to their limits and off', () => {
  assert.equal(model.stepThreshold('cpu', 90, 1), 95);
  assert.equal(model.stepThreshold('cpu', 95, 1), 'off');
  assert.equal(model.stepThreshold('cpu', 'off', 1), 'off');
  assert.equal(model.stepThreshold('cpu', 'off', -1), 95);
  assert.equal(model.stepThreshold('cpu', 50, -1), 50);
  assert.equal(model.stepThreshold('cpu', 87, 1), 90);
  assert.equal(model.stepThreshold('cpu', 87, -1), 85);
  let value = 128;
  const seen = [];
  while (value !== 'off') { seen.push(value); value = model.stepThreshold('swap', value, 1); }
  assert.deepEqual(seen, [128, 256, 512, 1024, 2048]);
});

test('changing or restoring one threshold keeps the other settings', () => {
  const settings = { cpuAlert: 80, other: 1 };
  assert.deepEqual(plain(model.withThreshold(settings, 'disk', 'off')), { cpuAlert: 80, other: 1, diskAlert: 'off' });
  assert.deepEqual(plain(model.withThreshold(settings, 'cpu', undefined)), { other: 1 });
  assert.deepEqual(plain(model.withThreshold(settings, 'cpu', 300)), settings);
  assert.deepEqual(settings, { cpuAlert: 80, other: 1 });
});

test('formatting hides unreadable values and never shows them as zero', () => {
  for (const name of ['Percent', 'Temperature', 'Frequency', 'Power', 'Bytes'])
    assert.equal(model[`format${name}`](null), '', name);
  assert.equal(model.formatPercent(0), '0%');
  assert.equal(model.formatTemperature(47.1), '47°');
  assert.equal(model.formatFrequency(3.94), '3.9 GHz');
  assert.equal(model.formatPower(7.51, (value, decimals) => value.toFixed(decimals).replace('.', ',')), '7,5 W');
  assert.equal(model.formatBytes(1023.6 * 1048576), '1.0 GiB');
  assert.equal(model.formatBytes(512 * 1048576), '512 MiB');
});

test('the state reads through FileView, pauses while locked and lists processes only for a panel', () => {
  const state = readFileSync(new URL('panels/resources/ResourceState.qml', shell), 'utf8');
  assert.match(state, /interval: 2000\n    repeat: true\n    running: !root\.locked\n/);
  assert.match(state, /running: root\.viewed && !root\.locked\n/);
  assert.equal(state.match(/processesProc\.running = true/g).length, 1);
  const entry = readFileSync(new URL('shell.qml', shell), 'utf8');
  assert.equal(entry.match(/Resources\.ResourceState \{/g).length, 1);
  assert.match(entry, /locked: desktopShell\.notificationService\.lockedNow/);
});

test('indicator bars stay within 36 pixels for any number of cores', () => {
  assert.deepEqual(plain(model.coreBars(0)), { bar: 0, step: 0, width: 0 });
  assert.deepEqual(plain(model.coreBars(4)), { bar: 4, step: 5, width: 19 });
  assert.deepEqual(plain(model.coreBars(8)), { bar: 3, step: 4, width: 31 });
  assert.deepEqual(plain(model.coreBars(12)), { bar: 2, step: 3, width: 35 });
  assert.deepEqual(plain(model.coreBars(16)), { bar: 1, step: 2, width: 31 });
  for (let cores = 1; cores <= 128; cores++) {
    const { bar, width } = model.coreBars(cores);
    assert.ok(bar > 0 && width > 0 && width <= 36.001, `${cores} cores: ${width}`);
  }
});

test('used and total show a shared unit once', () => {
  const GiB = 1024 ** 3;
  assert.equal(model.formatUsage({ used: 5.2 * GiB, total: 14.8 * GiB }), '5.2 / 14.8 GiB');
  assert.equal(model.formatUsage({ used: GiB / 2, total: 14.8 * GiB }), '512 MiB / 14.8 GiB');
});
