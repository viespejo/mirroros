import test from 'node:test';
import assert from 'node:assert/strict';
import { withDigest } from '../../../install/plan/digest-plan.mjs';
import { renderPlan } from '../../../install/plan/render-plan.mjs';
import { loadPlanOverride, loadProfileDefinition } from '../../../install/plan/resolve-choices.mjs';
import { operationSequence, validatePlan } from '../../../install/plan/validate-plan.mjs';
import { STORAGE_OPTION_NAMES } from './build-fixtures.mjs';
import { assets, generate, t14sFacts, targetsRoot } from './helpers.mjs';

// The hibernate mode is a configure setting (ADR 0055): plans neither carry it nor accept it.
const TARGET_ID = 'thinkpad-t14s-gen1-amd';
const KIND = 'configure_hibernate_mode';
const codes = reasons => reasons.map(item => item.code);

function t14sPlan(choices = {}) {
  return generate({
    factsDocument: t14sFacts(),
    override: loadPlanOverride(targetsRoot, TARGET_ID),
    profileDefinition: loadProfileDefinition(targetsRoot, TARGET_ID),
    choices,
  }).plan;
}

test('a matched T14s plan has the common operations and no hibernate mode', () => {
  for (const storage_option of STORAGE_OPTION_NAMES) {
    for (const hibernation of [true, false]) {
      const plan = t14sPlan({ storage_option, hibernation });
      assert.equal(plan.format_version, 7);
      assert.deepEqual(plan.target.profile, { status: 'matched', profile_id: TARGET_ID });
      assert.equal('hibernate_mode' in plan.choices, false);
      assert.deepEqual(plan.operations.map(operation => operation.kind), operationSequence(storage_option, hibernation));
      assert.doesNotMatch(renderPlan(plan), /hibernate_mode/);
      assert.deepEqual(validatePlan(plan, { facts: t14sFacts(), assets }), []);
    }
  }
});

test('a plan with the retired value or operation is rejected', () => {
  const value = t14sPlan();
  value.choices.hibernate_mode = { value: 'shutdown', provenance: 'arch_guidance', source: 'override', editable: false };
  assert.deepEqual(codes(validatePlan(withDigest(value), { assets })), ['plan_unknown_field']);
  const operation = t14sPlan();
  const index = operation.operations.findIndex(item => item.kind === 'create_swapfile');
  operation.operations.splice(index + 1, 0, {
    id: KIND, kind: KIND, destructive: false, parameters: { hibernate_mode: 'shutdown' }, description: 'Retired.',
  });
  assert.ok(codes(validatePlan(withDigest(operation), { assets })).includes('operation_kind_unknown'));
});

test('a format 6 plan is rejected with regeneration guidance', () => {
  const plan = t14sPlan();
  plan.format_version = 6;
  const reasons = validatePlan(withDigest(plan), { assets });
  assert.deepEqual(codes(reasons), ['plan_format_unsupported']);
  assert.match(reasons[0].next_step, /not migrated; regenerate/);
});
