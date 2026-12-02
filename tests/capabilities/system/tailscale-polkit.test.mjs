import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

let rule;
const Result = { YES: 'yes', AUTH_SELF: 'auth_self', NOT_HANDLED: 'not_handled' };
const step = new URL('../../../capabilities/system/tailscale/', import.meta.url);
vm.runInNewContext(readFileSync(new URL('50-mirroros-tailscale.rules', step), 'utf8'), {
  polkit: { Result, addRule(fn) { rule = fn; } },
});

const ownUnit = 'mirroros-tailscale-operator@alice.service';
const daemon = 'tailscaled.service';
const manageUnits = 'org.freedesktop.systemd1.manage-units';
function evaluate(unit, verb, subject = {}, id = manageUnits) {
  return rule({ id, lookup: key => ({ unit, verb })[key] }, {
    local: true, active: true, user: 'alice', ...subject,
  });
}

test('only daemon start/stop and a self-authenticated grant are handled', () => {
  assert.equal(evaluate(daemon, 'start'), Result.YES);
  assert.equal(evaluate(daemon, 'stop'), Result.YES);
  assert.equal(evaluate(ownUnit, 'start'), Result.AUTH_SELF);
  for (const verb of ['enable', 'restart', 'mask', 'reload', 'try-restart', undefined]) {
    assert.equal(evaluate(daemon, verb), Result.NOT_HANDLED);
    assert.equal(evaluate(ownUnit, verb), Result.NOT_HANDLED);
  }
  assert.equal(evaluate(ownUnit, 'stop'), Result.NOT_HANDLED);
  for (const unit of ['mirroros-tailscale-operator@bob.service', 'mirroros-tailscale-operator@.service',
    'mirroros-tailscale-operator@alice.service.extra', 'unrelated.service', undefined]) {
    assert.equal(evaluate(unit, 'start'), Result.NOT_HANDLED);
  }
});

test('other actions and inactive or remote subjects fall through', () => {
  for (const unit of [daemon, ownUnit]) {
    assert.equal(evaluate(unit, 'start', { active: false }), Result.NOT_HANDLED);
    assert.equal(evaluate(unit, 'start', { local: false }), Result.NOT_HANDLED);
    assert.equal(evaluate(unit, 'start', {}, 'org.freedesktop.systemd1.manage-unit-files'), Result.NOT_HANDLED);
  }
});

test('the operator unit only sets the operator and has no install target', () => {
  const unit = readFileSync(new URL('mirroros-tailscale-operator@.service', step), 'utf8');
  assert.match(unit, /^Type=oneshot$/m);
  assert.deepEqual(unit.match(/^Exec\w*=.*$/gm), ['ExecStart=/usr/bin/tailscale set --operator=%i']);
  assert.doesNotMatch(unit, /^\[Install\]/m);
});
