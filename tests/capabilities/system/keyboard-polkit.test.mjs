// The packaged polkit rule (ADR 0033, DEC-018) evaluated in node:vm with a stubbed polkit object and polkit.spawn.
// Only start and stop of the subject's own active, local wayland session instance on seat0 return YES.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const recipe = fs.readFileSync(path.join(root, 'capabilities/system/keyboard/kanata/PKGBUILD'), 'utf8');
const block = /<<'POLKIT'\n([\s\S]*?)\nPOLKIT\n/.exec(recipe);
assert.ok(block, 'the recipe carries the inline polkit rule');
const rule = block[1];

const graphical = { Name: 'alice', Class: 'user', Type: 'wayland', Seat: 'seat0', Remote: 'no', Active: 'yes' };

// Evaluates the rule once and returns the result for one request plus the spawned commands.
function decide({ actionId = 'org.freedesktop.systemd1.manage-units', unit = 'mirroros-kanata@11.service',
  verb = 'start', subject = {}, sessions = { 11: graphical }, spawnError = null, raw = null } = {}) {
  const spawned = [];
  let registered = null;
  const polkit = {
    Result: { YES: 'yes', NO: 'no', NOT_HANDLED: null },
    addRule(fn) { registered = fn; },
    log() { throw new Error('the product rule must not log'); },
    spawn(argv) {
      spawned.push(Array.from(argv));
      if (spawnError) throw new Error(spawnError);
      if (raw !== null) return raw;
      const props = sessions[argv[3]];
      if (!props) throw new Error(`Failed to get session: No session '${argv[3]}' known`);
      return Object.entries(props).map(([key, value]) => `${key}=${value}`).join('\n') + '\n';
    },
  };
  vm.runInNewContext(rule, { polkit });
  assert.equal(typeof registered, 'function');
  const values = { unit, verb };
  const action = { id: actionId, lookup: key => values[key] };
  const result = registered(action, { user: 'alice', session: null, active: true, local: true, ...subject });
  return { result, spawned };
}

test('the subject may start and stop its own graphical session instance without a session attribution', () => {
  for (const verb of ['start', 'stop']) {
    const { result, spawned } = decide({ verb });
    assert.equal(result, 'yes');
    assert.deepEqual(spawned, [['/usr/bin/loginctl', '--no-pager', 'show-session', '11',
      '-p', 'Name', '-p', 'Class', '-p', 'Type', '-p', 'Seat', '-p', 'Remote', '-p', 'Active']]);
  }
});

test('a subject attributed to the requested session is allowed, one attributed to another session is not', () => {
  assert.equal(decide({ subject: { session: '11' } }).result, 'yes');
  const other = decide({ subject: { session: '27' } });
  assert.equal(other.result, null);
  assert.deepEqual(other.spawned, []);
});

test('every logind property mismatch falls through', () => {
  const mismatches = { Name: 'bob', Class: 'greeter', Type: 'tty', Seat: '', Remote: 'yes', Active: 'no' };
  for (const [key, value] of Object.entries(mismatches)) {
    const { result } = decide({ sessions: { 11: { ...graphical, [key]: value } } });
    assert.equal(result, null, `${key}=${value}`);
  }
  assert.equal(decide({ sessions: { 11: { ...graphical, Seat: 'seat1' } } }).result, null);
  assert.equal(decide({ sessions: { 11: { ...graphical, Type: 'x11' } } }).result, null);
});

test('a missing property, an unknown session or a spawn failure falls through', () => {
  const { Active, ...partial } = graphical;
  assert.equal(Active, 'yes');
  assert.equal(decide({ sessions: { 11: partial } }).result, null);
  assert.equal(decide({ unit: 'mirroros-kanata@12.service' }).result, null);
  assert.equal(decide({ spawnError: 'loginctl exited with status 1' }).result, null);
  assert.equal(decide({ raw: '' }).result, null);
});

test('inactive or remote subjects fall through without querying logind', () => {
  for (const subject of [{ active: false }, { local: false }]) {
    const { result, spawned } = decide({ subject });
    assert.equal(result, null);
    assert.deepEqual(spawned, []);
  }
});

test('other verbs, units, instances and actions fall through without querying logind', () => {
  const cases = [
    { verb: 'restart' }, { verb: 'reload' }, { verb: 'enable' }, { verb: 'kill' }, { verb: null },
    { unit: 'mirroros-kanata@.service' }, { unit: 'mirroros-kanata@self.service' },
    { unit: 'mirroros-kanata@11 .service' }, { unit: 'mirroros-kanata@11.service.d' },
    { unit: 'mirroros-kanata@1a.service' }, { unit: 'other@11.service' }, { unit: 'sshd.service' },
    { unit: null },
    { actionId: 'org.freedesktop.systemd1.manage-unit-files' },
    { actionId: 'org.freedesktop.systemd1.reload-daemon' },
    { actionId: 'org.freedesktop.login1.power-off' },
  ];
  for (const request of cases) {
    const { result, spawned } = decide(request);
    assert.equal(result, null, JSON.stringify(request));
    assert.deepEqual(spawned, [], JSON.stringify(request));
  }
});

test('the rule is ES5 for polkit duktape and only addresses manage-units', () => {
  assert.doesNotMatch(rule, /\b(let|const|class)\b|=>|`/);
  assert.match(rule, /action\.id !== "org\.freedesktop\.systemd1\.manage-units"/);
  assert.doesNotMatch(rule, /polkit\.log/);
});
