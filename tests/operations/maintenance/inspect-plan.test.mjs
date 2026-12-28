import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { reviewRetirements } from '../../../operations/lib/maintenance/changes.mjs';
import { analyze } from '../../../operations/lib/maintenance/main.mjs';
import { archNews, archPreflight } from '../../../operations/lib/maintenance/preflight.mjs';
import { digest, execute, repository } from '../../../operations/lib/maintenance/revision.mjs';
import { registryPath } from '../../../operations/lib/maintenance/registry.mjs';

const registry = { schema_version: 1, packages: [] };
const operations = fileURLToPath(new URL('../../../operations', import.meta.url));
// The privileged runner's own validator, so written plans are checked by their real reader.
const validPlan = path => execute('bash', ['-c', 'source "$1" && maintenance_plan_valid "$2"', 'bash',
  join(operations, 'lib/maintenance/approved-input.sh'), path]).status === 0;
const binary = Buffer.from([0, 0xff, 0x7f, 0xfe, 0x00]);
function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), 'mirroros-maintenance-test-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const checkout = join(root, 'repo');
  mkdirSync(checkout);
  function git(...args) {
    const result = execute('git', ['-C', checkout, ...args]);
    assert.equal(result.status, 0, result.stderr);
    return result.stdout.trim();
  }
  function put(path, content) {
    const file = join(checkout, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, content);
  }
  function commit(message) {
    git('add', '.');
    git('-c', 'user.name=MirrorOS Test', '-c', 'user.email=test@example.invalid', '-c', 'commit.gpgsign=false', 'commit', '-m', message);
    return git('rev-parse', 'HEAD');
  }
  git('init', '-q');
  put(registryPath, JSON.stringify(registry));
  put('operations/configure', 'original');
  put('image/builder/fixture', 'builder');
  put('targets/fixture', 'target');
  const a = commit('A');
  put('operations/first', 'intermediate');
  const intermediate = commit('Intermediate');
  put('operations/binary', binary);
  const b = commit('B');
  const input = { mode: 'plan', checkout, candidate: b };
  const deps = {
    installation: { active: { revision: a, commit: a, exact: true, legacy: false }, iso: { commit: a }, state: null },
    inventory: { installed: [{ name: 'official', version: '1' }, { name: 'foreign', version: '2' }],
      foreign: [{ name: 'foreign', version: '2' }] },
    arch: { available: true, updates: [], blockers: [] }, readNews: async () => ({ available: true, items: [] }),
    fallback: registry, cache: join(root, 'cache'), readBootLayout: () => 'systemd-boot', readFixes: async () => [],
  };
  return { input, deps, intermediate, b, put, commit, root };
}

test('inspect reads the full range without staging; plan stages exact binary bytes deterministically', async t => {
  const { input, deps, intermediate, b } = fixture(t);
  const inspection = await analyze({ ...input, mode: 'inspect' }, deps);
  assert.deepEqual(inspection.output.range.commits, [intermediate, b]);
  assert.deepEqual(inspection.output.range.changed, ['operations/binary', 'operations/first']);
  assert.deepEqual(inspection.output.packages.arch.map(row => row.name), ['official']);
  assert.deepEqual(inspection.output.packages.user_managed.map(row => row.name), ['foreign']);
  assert.equal(existsSync(deps.cache), false);
  const plan = await analyze(input, deps);
  const again = await analyze(input, deps);
  assert.equal(plan.status, 0);
  assert.deepEqual(plan.output.actions, again.output.actions);
  assert.equal(plan.output.staged.sha256, again.output.staged.sha256);
  assert.deepEqual(readFileSync(join(plan.output.staged.directory, 'operations/binary')), binary);
  const manifest = JSON.parse(readFileSync(plan.output.staged.manifest));
  assert.equal(manifest.commit, b);
  assert.equal(manifest.entries.find(entry => entry.path === 'operations/binary').sha256, digest(binary));
  assert.equal(plan.output.plan_sha256, digest(readFileSync(plan.output.plan_path)));
});

test('plan emits the additions action only from automatic preparation and an advertising installed runner', async t => {
  const { input, deps } = fixture(t);
  const kind = 'arch-upgrade-hyprlock-additions';
  const stage = { kind, directory: join(deps.cache, 'prepared'), inventory_sha256: 'a'.repeat(64),
    explicit_sha256: 'b'.repeat(64), manifest_sha256: 'c'.repeat(64), sync: [{ repo: 'extra', sha256: 'd'.repeat(64) }],
    packages: [{ name: 'official', installed: '1', version: '2' }, { name: 'hyprlock-mirroros', installed: '1', version: '2' },
      { name: 'dependency', installed: null, version: '1' }] };
  const diagnostic = "installing hyprgraphics breaks dependency 'libhyprgraphics.so=6-64' required by hyprlock-mirroros";
  const arch = { available: true, updates: [{ name: 'official', installed: '1', candidate: '2' }],
    blockers: [{ id: 'arch-transaction-resolution', detail: diagnostic }] };
  delete deps.arch;
  deps.readArch = (_run, review) => ({ ...arch, hyprlock_review: review?.({ diagnostic }) });
  const options = { ...input, 'accept-risk': ['external-compatibility'] };
  const unsupported = await analyze(options, { ...deps, supports: () => false });
  assert.equal(unsupported.status, 2);
  assert.equal(unsupported.output.plan_path, undefined);
  const supports = (active, action) => active.revision === deps.installation.active.revision && action === kind;
  const missing = await analyze(options, { ...deps, supports });
  assert.ok(missing.output.blockers.some(blocker => blocker.id === 'hyprlock-local-artifact-required'));
  assert.equal(missing.output.plan_path, undefined);
  const locker = join(deps.cache, 'hyprlock-lockers', input.candidate);
  mkdirSync(locker, { recursive: true });
  writeFileSync(join(locker, 'hyprlock-set.json'), '{}');
  const reviewHyprlock = context => {
    assert.equal(context.directory, locker);
    assert.equal(context.prepare.root, join(deps.cache, 'hyprlock-sets', input.candidate));
    return { state: 'prepared-additions', candidate: input.candidate, action: stage };
  };
  const plan = await analyze(options, { ...deps, supports, reviewHyprlock });
  assert.equal(plan.status, 0);
  assert.equal(plan.output.restart, 'reboot-required');
  assert.equal(plan.output.arch.resolved_blocker.detail, diagnostic);
  assert.deepEqual(plan.output.actions.map(action => action.kind), [kind, 'configure', 'activate', 'verify']);
  assert.deepEqual(plan.output.actions[0], stage);
  assert.equal(plan.output.plan_sha256, digest(readFileSync(plan.output.plan_path)));
});

test('a compatible runner missing pactrans offers only exact pacutils preparation', async t => {
  const { input, deps } = fixture(t);
  deps.arch = { available: true, updates: [], blockers: [{ id: 'arch-transaction-resolution',
    detail: "installing hyprgraphics breaks dependency 'libhyprgraphics.so=6-64' required by hyprlock-mirroros" }] };
  const supports = () => ({ missing: ['pactrans'], preparePacutils: true });
  const reviewHyprlock = () => assert.fail('must not prepare archives');
  const plan = await analyze(input, { ...deps, supports, reviewHyprlock, readPacutils: () => '0.15.0-2' });
  assert.equal(plan.status, 0);
  assert.equal(plan.output.mode, 'preparation');
  assert.equal(plan.output.staged, null);
  assert.deepEqual(plan.output.actions, [{ kind: 'prepare-pacutils', version: '0.15.0-2' }]);
  assert.equal(Object.hasOwn(plan.output, 'boot_layout'), false);
  assert.ok(validPlan(plan.output.plan_path));
  const blocked = await analyze(input, { ...deps, supports, reviewHyprlock, readPacutils: () => null });
  assert.equal(blocked.status, 2);
  assert.equal(blocked.output.plan_path, undefined);
  assert.ok(blocked.output.blockers.some(row => row.id === 'hyprlock-runner-tools-missing'));
});

test('a maintenance plan records systemd-boot, and the runner also accepts a plan without the field', async t => {
  const { input, deps, root } = fixture(t);
  const plan = await analyze(input, deps);
  assert.equal(plan.status, 0);
  assert.equal(plan.output.boot_layout, 'systemd-boot');
  assert.ok(validPlan(plan.output.plan_path));
  const written = JSON.parse(readFileSync(plan.output.plan_path));
  const variant = change => {
    const copy = structuredClone(written);
    change(copy);
    const path = join(root, 'variant.json');
    writeFileSync(path, JSON.stringify(copy));
    return validPlan(path);
  };
  assert.equal(variant(copy => { delete copy.boot_layout; }), true);
  assert.equal(variant(copy => { copy.boot_layout = 'limine'; }), false);
  const action = { kind: 'limine-update', directory: '/set', manifest_sha256: 'a'.repeat(64), recipe_sha256: 'b'.repeat(64),
    packages: ['limine-mkinitcpio-hook', 'limine-snapper-sync'].map(name => ({ name, version: '1.0-1' })) };
  assert.equal(variant(copy => {
    delete copy.boot_layout;
    copy.restart = 'reboot-required';
    copy.actions.splice(1, 0, action);
  }), false);
});

test('an unconfirmed boot layout blocks planning before staging', async t => {
  const { input, deps } = fixture(t);
  const blocked = await analyze(input, { ...deps, readBootLayout: () => 'unknown' });
  assert.equal(blocked.status, 2);
  assert.deepEqual(blocked.output.blockers.map(entry => entry.id), ['boot-layout-unconfirmed']);
  assert.equal(blocked.output.plan_path, undefined);
  assert.equal(existsSync(deps.cache), false);
});

test('a candidate whose registry contains the retired Limine action is rejected before staging', async t => {
  const { input, deps, put, commit } = fixture(t);
  const source = 'image/builder/aur/limine-tools.json';
  put(source, '{}');
  put(registryPath, JSON.stringify({ schema_version: 1, packages: [{ name: 'limine-snapper-sync', owner: 'image/builder',
    source, provenance: source, identity: [source], action: 'limine', scope: 'boot-limine', drift: 'package-set',
    check: ['pacman', '-Qk', 'limine-snapper-sync'] }] }));
  const candidate = commit('Register the retired action');
  await assert.rejects(analyze({ ...input, candidate }, deps), /Invalid or duplicate external package registry entry/);
  assert.equal(existsSync(deps.cache), false);
});

test('the retired Limine command and option are unknown', () => {
  const target = ['--checkout', '/nonexistent', '--candidate', 'a'.repeat(40)];
  const command = execute('bash', [join(operations, 'maintenance'), 'build-limine', ...target]);
  assert.equal(command.status, 2);
  assert.match(command.stderr, /Unsupported maintenance command/);
  const option = execute(process.execPath, [join(operations, 'lib/maintenance/main.mjs'), 'plan', ...target, '--limine-set', '/set']);
  assert.notEqual(option.status, 0);
  assert.match(option.stderr, /Unknown option '--limine-set'/);
});

test('plan rejects untracked changes and symbolic candidates', async t => {
  const { input, deps, put } = fixture(t);
  await assert.rejects(analyze({ ...input, candidate: 'HEAD' }, deps), /full commit/);
  put('untracked', 'change');
  await assert.rejects(analyze(input, deps), /clean checkout/);
  assert.equal(existsSync(deps.cache), false);
});

test('preparation is the only action without checkupdates, and blockers prevent staging', async t => {
  const { input, deps } = fixture(t);
  const blocked = await analyze(input, { ...deps, arch: { ...deps.arch, blockers: [{ id: 'broken-dependency' }] } });
  assert.equal(blocked.status, 2);
  assert.equal(existsSync(deps.cache), false);
  const prep = await analyze(input, { ...deps, arch: { available: false, updates: [], blockers: [] } });
  assert.equal(prep.status, 0);
  assert.deepEqual(prep.output.actions, [{ kind: 'prepare-pacman-contrib' }]);
  assert.equal(prep.output.staged, null);
});

test('an unresolved recorded attempt blocks both maintenance and preparation before staging', async t => {
  const { input, deps } = fixture(t);
  deps.installation.state = { phase: 'failed', status: 5, step: 'chrome-update', safe_retry: false };
  for (const arch of [deps.arch, { ...deps.arch, available: false }]) {
    const result = await analyze(input, { ...deps, arch });
    assert.equal(result.status, 2);
    assert.equal(result.output.ready, false);
    assert.equal(result.output.blockers[0].id, 'maintenance-attempt-unresolved');
    assert.deepEqual(result.output.actions, []);
    assert.equal(result.output.plan_path, undefined);
    assert.equal(existsSync(deps.cache), false);
  }
  deps.installation.state = { phase: 'running', status: null, safe_retry: false };
  assert.equal((await analyze(input, deps)).output.blockers[0].id, 'maintenance-attempt-unresolved');
  for (const state of [
    { phase: 'failed', status: 5, safe_retry: true },
    { phase: 'failed', status: 2, safe_retry: false },
  ]) {
    deps.installation.state = state;
    assert.equal((await analyze(input, deps)).status, 0);
  }
});

test('inexact legacy revision and its migration require explicit risk approvals', async t => {
  const { input, deps } = fixture(t);
  deps.installation.active.exact = false;
  deps.installation.active.legacy = true;
  const pending = await analyze(input, deps);
  assert.equal(pending.status, 2);
  assert.deepEqual(pending.output.risks.map(risk => risk.id), ['inexact-active', 'retirement-review', 'legacy-migration']);
  const approved = await analyze({ ...input, 'accept-risk': pending.output.risks.map(risk => risk.id) }, deps);
  assert.equal(approved.status, 0);
  assert.equal(approved.output.actions[0].kind, 'migrate-legacy-configure');
  await assert.rejects(analyze({ ...input, 'accept-risk': ['unknown'] }, deps), /inapplicable/);
});

test('archive changes made through export-ignore cannot omit committed entries', async t => {
  const { input, deps, put, commit } = fixture(t);
  put('.gitattributes', 'operations/binary export-ignore\n');
  const candidate = commit('Do not export a committed file');
  await assert.rejects(analyze({ ...input, candidate }, deps), /omits entries/);
});

test('preflight isolates the temporary databases and handles empty, missing and failed checks distinctly', () => {
  const calls = [];
  const successful = archPreflight((command, args, options) => {
    calls.push([command, args, options]);
    return { status: 0, stdout: command === 'checkupdates' ? 'linux 1 -> 2\n' :
      args[0] === '-Sup' ? 'core linux 2\n' : args[0] === '-Qq' ? 'linux\n' : '' };
  });
  assert.deepEqual(successful.updates, [{ name: 'linux', installed: '1', candidate: '2' }]);
  const database = calls[0][2].env.CHECKUPDATES_DB;
  assert.match(database, /mirroros-checkupdates-[^/]+\/db$/);
  assert.deepEqual(calls.map(([command, args]) => [command, args]), [
    ['checkupdates', []], ['pacman', ['-Qu', '--dbpath', database, '--logfile', '/dev/null']], ['pacman', ['-Dk']],
    ['pacman', ['-Sup', '--dbpath', database, '--logfile', '/dev/null', '--noconfirm', '--print-format', '%r %n %v %D']],
    ['pacman', ['-Qq', '--dbpath', database, '--logfile', '/dev/null']],
  ]);
  assert.deepEqual(successful.blockers, []);
  assert.equal(existsSync(dirname(database)), false);
  assert.equal(archPreflight(command => ({ status: command === 'checkupdates' ? 2 : 0, stdout: '' })).updates.length, 0);
  assert.equal(archPreflight(() => ({ error: { code: 'ENOENT' } })).available, false);
  assert.throws(() => archPreflight(() => ({ status: 1 })), /temporary Arch databases/);
});

test('held packages with a newer version are reported without entering the upgrade', async t => {
  const { input, deps } = fixture(t);
  const preflight = (updates, pending) => archPreflight((command, args) => {
    if (command === 'checkupdates') return { status: updates ? 0 : 2, stdout: updates };
    if (args[0] === '-Qu') return pending;
    return { status: 0, stdout: args[0] === '-Sup' ? 'core linux 2\n' : args[0] === '-Qq' ? 'linux\nfirmware\n' : '' };
  });
  const row = 'firmware 1-1 -> 2-1 [ignored]\n';
  const held = [{ name: 'firmware', installed: '1-1', candidate: '2-1' }];
  const arch = preflight('linux 1 -> 2\n', { status: 0, stdout: `linux 1 -> 2\n${row}` });
  assert.deepEqual(arch.held, held);
  assert.deepEqual(arch.updates, [{ name: 'linux', installed: '1', candidate: '2' }]);
  assert.deepEqual(arch.blockers, []);
  assert.deepEqual(preflight('', { status: 0, stdout: row }).held, held);
  assert.equal('held' in preflight('', { status: 1, stdout: '' }), false);
  assert.throws(() => preflight('', { status: 2, stdout: '' }), /held Arch updates/);
  assert.throws(() => preflight('', { status: 0, stdout: 'firmware [ignored]\n' }), /Unexpected pacman output/);

  const planned = await analyze({ ...input, 'accept-risk': ['external-compatibility'] }, { ...deps, arch });
  assert.equal(planned.status, 0);
  assert.deepEqual(planned.output.arch.held, held);
  assert.deepEqual(planned.output.actions[0], { kind: 'arch-upgrade', updates: arch.updates });
  assert.equal(validPlan(planned.output.plan_path), true);
});

test('ordinary Arch additions are reviewed and require active runner support', async t => {
  const { input, deps } = fixture(t);
  const preflight = (resolved, installed = 'webkit2gtk-4.1\n') => archPreflight((command, args) => ({
    status: 0, stdout: command === 'checkupdates' ? 'webkit2gtk-4.1 2.54.4-1 -> 2.54.5-1\n' :
      args[0] === '-Sup' ? resolved : args[0] === '-Qq' ? installed : '',
  }));
  const upgrade = 'extra webkit2gtk-4.1 2.54.5-1 librice';
  const targets = `extra librice 0.4.3-1 openssl\n${upgrade}\n`;
  const arch = preflight(targets);
  assert.deepEqual(arch.additions, [{ repo: 'extra', name: 'librice', candidate: '0.4.3-1', required_by: ['webkit2gtk-4.1'] }]);
  for (const result of [preflight(`${targets}extra unreviewed 1\n`), preflight(targets.replace('extra librice', 'custom librice')),
    preflight(targets, 'webkit2gtk-4.1\nlibrice\n'), preflight(targets.replace('2.54.5-1', '2.54.6-1'))]) {
    assert.equal(result.blockers[0].id, 'arch-transaction-targets');
  }
  const blocked = await analyze(input, { ...deps, arch, supports: () => false });
  assert.equal(blocked.status, 2);
  assert.equal(blocked.output.blockers[0].id, 'arch-additions-runner-unsupported');
  assert.equal(existsSync(deps.cache), false);
  const result = await analyze({ ...input, 'accept-risk': ['external-compatibility'] }, {
    ...deps, arch, supports: (_active, action) => action === 'arch-upgrade-additions',
  });
  assert.equal(result.status, 0);
  assert.deepEqual(result.output.actions[0], { kind: 'arch-upgrade-additions', updates: arch.updates, additions: arch.additions });
});

test('a pacman soname conflict blocks planning before the candidate is staged', async t => {
  const { input, deps } = fixture(t);
  const conflict = ":: installing hyprgraphics (0.8.0-1) breaks dependency 'libhyprgraphics.so=6-64' required by hyprlock-mirroros";
  const arch = archPreflight((command, args) => {
    if (command === 'checkupdates') return { status: 0, stdout: 'hyprgraphics 0.7.0-1 -> 0.8.0-1\n' };
    if (args[0] === '-Dk') return { status: 0 };
    if (args[0] === '-Qu') return { status: 1, stdout: '' };
    assert.equal(args[0], '-Sup');
    return { status: 1, stderr: 'error: failed to prepare transaction (could not satisfy dependencies)\n', stdout: conflict };
  });
  const planned = await analyze(input, { ...deps, arch });
  assert.equal(planned.status, 2);
  assert.equal(planned.output.ready, false);
  assert.deepEqual(planned.output.blockers, [{ id: 'arch-transaction-resolution',
    detail: `error: failed to prepare transaction (could not satisfy dependencies)\n${conflict}` }]);
  assert.equal(existsSync(deps.cache), false);
});

test('coordinated Hyprlock review uses temporary databases and cannot stage an apply plan', async t => {
  const { input, deps } = fixture(t);
  let temp;
  const readArch = (_run, review) => archPreflight((command, args) => {
    if (command === 'checkupdates') return { status: 0, stdout: 'hyprgraphics 0.7.0-1 -> 0.8.0-1\n' };
    if (args[0] === '-Dk') return { status: 0 };
    return { status: 1, stderr: 'ABI blocker' };
  }, context => {
    assert.equal(typeof review, 'function');
    temp = dirname(context.database);
    assert.equal(existsSync(temp), true);
    return { state: 'resolved', candidate: input.candidate, packages: [] };
  });
  const result = await analyze({ ...input, 'hyprlock-set': '/review-only' }, { ...deps, arch: undefined, readArch });
  assert.equal(result.status, 2);
  assert.equal(result.output.arch.hyprlock_review.state, 'resolved');
  assert.equal(result.output.blockers.at(-1).id, 'hyprlock-runner-unsupported');
  assert.equal(result.output.ready, false);
  assert.deepEqual(result.output.actions, []);
  assert.equal(Object.hasOwn(result.output, 'plan_path'), false);
  assert.equal(existsSync(deps.cache), false);
  assert.equal(existsSync(temp), false);
});

test('the official dependency additions diagnostic never creates an apply plan', async t => {
  const { input, deps } = fixture(t);
  const review = { state: 'additions-blocked', additions: [{ name: 'librist' }], detail: 'Additions are not allowed.' };
  const arch = { ...deps.arch, blockers: [{ id: 'arch-transaction-resolution' }], hyprlock_review: review };
  const result = await analyze({ ...input, 'hyprlock-set': '/review-only' }, { ...deps, arch });
  assert.equal(result.status, 2);
  assert.equal(result.output.ready, false);
  assert.deepEqual(result.output.actions, []);
  assert.deepEqual(result.output.arch.hyprlock_review, review);
  assert.deepEqual(result.output.blockers.at(-1), { id: 'hyprlock-dependency-additions', detail: review.detail });
  assert.equal(existsSync(deps.cache), false);
});

test('retirement is proposed only for an unmodified tracked file bound to A', t => {
  const { input, put, commit, root } = fixture(t);
  put('capabilities/system/example/apply', 'cfg_tracked_file "$STEP_DIR/example" /etc/example 0644\n');
  put('capabilities/system/example/example', 'original');
  const a = commit('Deliver tracked file');
  put('capabilities/system/example/apply', '# Retired\n');
  const b = commit('Retire tracked file');
  const destination = join(root, 'etc/example');
  const record = join(root, 'var/lib/mirroros/configure/delivered/etc/example.sha256');
  for (const [file, content] of [[destination, 'original'], [record, digest('original')]]) {
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, content);
  }
  const review = () => reviewRetirements(repository(input.checkout), a, b, root).files[0].disposition;
  assert.equal(review(), 'propose-retirement');
  writeFileSync(destination, 'modified');
  assert.equal(review(), 'preserve');
});

test('Arch news reviews report unavailable feeds without pretending there is no news', async () => {
  assert.equal((await archNews(async () => { throw new Error('offline'); })).available, false);
  const news = await archNews(async () => ({ ok: true, text: async () => '<rss><item><title>Review</title><link>https://archlinux.org/news/</link><pubDate>Today</pubDate></item></rss>' }));
  assert.deepEqual(news.items, [{ title: 'Review', url: 'https://archlinux.org/news/', published: 'Today' }]);
});
