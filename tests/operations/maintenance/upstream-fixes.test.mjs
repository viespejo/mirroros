import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { inspectAndNotify, noticeCandidates, sendNotices } from '../../../operations/lib/maintenance/notify.mjs';
import { upstreamFixes } from '../../../operations/lib/maintenance/upstream-fixes.mjs';

const framework = { sys_vendor: 'Framework', product_name: 'Laptop 13 (AMD Ryzen AI 300 Series)' };
const arch = { available: true, updates: [], blockers: [] };
const news = { available: true, items: [] };
const inventory = { installed: [{ name: 'linux', version: '7.3.11.arch1-2' }], foreign: [] };
const source = 'static const struct dev_pm_ops amdgpu_pm_ops = {';

// Serves the real registry: two GitLab issues and one kernel source file.
function network({ states = {}, kernel = source, calls = [] } = {}) {
  return async url => {
    calls.push(url);
    const issue = /\/api\/v4\/projects\/drm%2Famd\/issues\/(\d+)$/.exec(url)?.[1];
    const body = !issue ? kernel : issue in states ? states[issue] : 'opened';
    if (body === null) throw new Error('offline');
    return { ok: true, text: async () => issue ? JSON.stringify({ state: body }) : body };
  };
}
const read = (options, input = {}) => upstreamFixes({ arch, inventory, ...input },
  { readMachine: name => framework[name], fetchUrl: network(options) });
const kinds = fixes => noticeCandidates({ state: null, arch, news, upstream_fixes: fixes }, []).map(({ kind }) => kind);

test('only the exact target identity makes requests', async () => {
  const calls = [];
  const fetchUrl = network({ calls });
  assert.deepEqual(await upstreamFixes({ arch, inventory }, { readMachine: () => 'LENOVO', fetchUrl }), []);
  assert.deepEqual(await upstreamFixes({ arch, inventory }, { readMachine: () => null, fetchUrl }), []);
  assert.deepEqual(calls, []);
});

test('open reports and a kernel without the fix send no notice', async () => {
  const [fix] = await read();
  assert.deepEqual(fix.issues.map(({ state }) => state), ['opened', 'opened']);
  assert.deepEqual(fix.kernel, { version: '7.3.11.arch1-2', state: 'absent' });
  assert.deepEqual(kinds([fix]), []);
});

test('a closed report and a kernel with the fix send separate notices, once each', async t => {
  const cache = mkdtempSync(join(tmpdir(), 'mirroros-fixes-'));
  t.after(() => rmSync(cache, { recursive: true, force: true }));
  const sent = async options => sendNotices(noticeCandidates(
    { state: null, arch, news, upstream_fixes: await read(options) }, []), cache, () => ({ status: 0 }));
  const states = { 5379: 'closed' };
  const kernel = `${source} .freeze_late = `;
  assert.deepEqual(await sent({ states }), ['upstream-issue-framework-amdgpu-hibernation']);
  assert.deepEqual(await sent({ states }), []);
  assert.deepEqual(await sent({ states, kernel }), ['upstream-kernel-framework-amdgpu-hibernation']);
  assert.deepEqual(await sent({ states, kernel }), []);
});

test('the offered kernel is checked before the installed one, also when it is held', async () => {
  for (const field of ['updates', 'held']) {
    const calls = [];
    const offered = { ...arch, [field]: [{ name: 'linux', installed: '7.3.11.arch1-2', candidate: '7.4.1.arch1-1' }] };
    const [fix] = await read({ calls }, { arch: offered });
    assert.equal(fix.kernel.version, '7.4.1.arch1-1');
    assert.ok(calls.some(url => url.includes('/gregkh/linux/v7.4.1/')));
  }
});

test('failures and unexpected content are unavailable, never a fix', async () => {
  const [offline] = await read({ states: { 5379: 'closed', 5788: null }, kernel: null });
  assert.deepEqual(offline.issues.map(({ state }) => state), ['closed', 'unavailable']);
  assert.equal(offline.kernel.state, 'unavailable');
  assert.deepEqual(kinds([offline]), []);
  const [page] = await read({ states: { 5379: 'unknown' }, kernel: '<html>freeze_late</html>' });
  assert.deepEqual([page.issues[0].state, page.kernel.state], ['unavailable', 'unavailable']);
  const [unknown] = await read({}, { inventory: { installed: [], foreign: [] } });
  assert.deepEqual(unknown.kernel, { version: null, state: 'unavailable' });
});

test('an unavailable source is a reported problem that keeps the other notices', async t => {
  const cache = mkdtempSync(join(tmpdir(), 'mirroros-fixes-'));
  t.after(() => rmSync(cache, { recursive: true, force: true }));
  const upstream_fixes = await read({ states: { 5379: 'closed' }, kernel: null });
  const result = await inspectAndNotify({ mode: 'inspect', notify: true }, {
    analyze: async () => ({ output: { state: null, arch, news, refs: [], upstream_fixes } }),
    installedIdentity: () => ({ active: {}, state: null }), archPreflight: () => arch, readPackages: () => inventory,
    openRepository: () => { throw new Error('no checkout'); }, cache, run: () => ({ status: 0 }),
  });
  assert.deepEqual(result.output.notifications.sent, ['upstream-issue-framework-amdgpu-hibernation']);
  assert.ok(result.output.notifications.problems.includes('The state of a watched upstream fix is unavailable.'));
  assert.equal(result.status, 5);
});
