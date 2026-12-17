import assert from 'node:assert/strict';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { bindLiminePackageSet, buildLiminePackageManifest, limineRecipePaths } from '../../../image/builder/lib/build-documents-core.mjs';
import { reviewRetirements } from '../../../operations/lib/maintenance/changes.mjs';
import { inspectLimineSet, reuseLimineSet } from '../../../operations/lib/maintenance/limine.mjs';
import { analyze } from '../../../operations/lib/maintenance/main.mjs';
import { archNews, archPreflight } from '../../../operations/lib/maintenance/preflight.mjs';
import { digest, execute, repository } from '../../../operations/lib/maintenance/revision.mjs';
import { registryPath } from '../../../operations/lib/maintenance/registry.mjs';

const registry = { schema_version: 1, packages: [] };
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
    fallback: registry, cache: join(root, 'cache'),
  };
  return { input, deps, intermediate, b, put, commit, root };
}

test('ordinary additions may bind an explicitly selected staged runner bridge', async t => {
  const { input, deps } = fixture(t);
  deps.arch.updates = [{ name: 'official', installed: '1', candidate: '2' }];
  deps.arch.additions = [{ name: 'dependency', candidate: '1', repo: 'extra', required_by: ['official'] }];
  deps.supports = () => false;
  const sha = '3'.repeat(64);
  const release = { schema_version: 1, plan_schema_version: 1, action: 'arch-upgrade-additions',
    candidate: input.candidate, active_revision: deps.installation.active.revision };
  const options = { ...input, 'runner-bridge': sha, 'accept-risk': ['external-compatibility'] };
  const plan = await analyze(options, { ...deps, describeBridge: approved => {
    assert.equal(approved, sha);
    return release;
  } });
  assert.equal(plan.status, 0);
  assert.equal(plan.output.actions[0].kind, 'arch-upgrade-additions');
  assert.deepEqual(JSON.parse(readFileSync(plan.output.plan_path)).runner_bridge, { manifest_sha256: sha });
  for (const invalid of [null, { ...release, candidate: '4'.repeat(40) }, { ...release, active_revision: '5'.repeat(40) }]) {
    const blocked = await analyze(options, { ...deps, describeBridge: () => invalid });
    assert.equal(blocked.status, 2);
    assert.equal(blocked.output.plan_path, undefined);
    assert.ok(blocked.output.blockers.some(blocker => blocker.id === 'runner-bridge-unavailable'));
  }
  deps.installation.state = { phase: 'failed', safe_retry: false, status: 2 };
  const failed = await analyze(options, { ...deps, describeBridge: () => assert.fail('Failed state must block release selection.') });
  assert.equal(failed.status, 2);
  assert.equal(failed.output.plan_path, undefined);
});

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
  const blocked = await analyze(input, { ...deps, supports, reviewHyprlock, readPacutils: () => null });
  assert.equal(blocked.status, 2);
  assert.equal(blocked.output.plan_path, undefined);
  assert.ok(blocked.output.blockers.some(row => row.id === 'hyprlock-runner-tools-missing'));
});

test('a Gradle metadata change requires a complete B-bound Limine set before approval', async t => {
  const { input, deps, put, commit, root } = fixture(t);
  const fromProject = path => readFileSync(new URL(`../../../${path}`, import.meta.url));
  const source = 'image/builder/aur/limine-tools.json';
  const actual = JSON.parse(fromProject(registryPath));
  const entries = actual.packages.filter(entry => entry.action === 'limine');
  put(registryPath, JSON.stringify({ schema_version: 1, packages: entries }));
  put(entries[0].provenance, 'Approved Limine provenance');
  for (const path of limineRecipePaths) put(`image/builder/${path}`, fromProject(`image/builder/${path}`));
  const a = commit('Add the initial Limine recipe');
  deps.installation.active = { revision: a, commit: a, exact: true, legacy: false };
  deps.inventory.installed = entries.map(({ name }) => ({ name, version: '1.0-1' }));
  deps.readBootLayout = () => 'limine';
  const metadata = 'image/builder/aur/limine-mkinitcpio-hook.verification-metadata.xml';
  put(metadata, `${fromProject(metadata)}<!-- updated verification input -->\n`);
  const candidate = commit('Change only the Limine Gradle metadata');
  const pending = await analyze({ ...input, candidate }, deps);
  assert.equal(pending.status, 2);
  assert.equal(pending.output.blockers[0].id, 'limine-set-required');
  assert.equal(existsSync(deps.cache), false);
  for (const layout of ['ambiguous', 'unknown']) {
    const blocked = await analyze({ ...input, candidate }, { ...deps, readBootLayout: () => layout });
    assert.equal(blocked.status, 2);
    assert.equal(blocked.output.plan_path, undefined);
    assert.deepEqual(blocked.output.blockers.map(entry => entry.id), ['boot-layout-unconfirmed']);
  }
  const systemd = await analyze({ ...input, candidate }, { ...deps,
    inventory: { installed: [], foreign: [] }, readBootLayout: () => 'systemd-boot' });
  assert.equal(systemd.status, 0);
  assert.equal(systemd.output.boot_layout, 'systemd-boot');
  assert.equal(systemd.output.actions.some(entry => entry.kind === 'limine-update'), false);
  assert.ok(systemd.output.packages.mirroros_managed.every(entry => entry.applicable === false && !entry.drifted));
  const directory = join(root, 'trusted local set');
  mkdirSync(directory);
  const recipe = JSON.parse(fromProject(source));
  const rows = recipe.packages.map(({ name, aur_commit, upstream_commit }) =>
    [name, '1.0-1', `${name}-1.0-1-x86_64.pkg.tar.zst`, aur_commit, upstream_commit]);
  const hashes = {};
  for (const [name, , file] of rows) {
    writeFileSync(join(directory, file), name);
    hashes[file] = digest(name);
  }
  const manifest = bindLiminePackageSet(buildLiminePackageManifest(recipe, rows, hashes),
    join(input.checkout, 'image/builder'), candidate, `sha256:${'a'.repeat(64)}`);
  writeFileSync(join(directory, 'packages.json'), JSON.stringify(manifest));
  const plan = await analyze({ ...input, candidate, 'limine-set': directory }, deps);
  assert.equal(plan.status, 0);
  assert.equal(plan.output.restart, 'reboot-required');
  const action = plan.output.actions.find(entry => entry.kind === 'limine-update');
  assert.deepEqual(action.packages.map(entry => entry.name), entries.map(entry => entry.name));
  assert.equal(action.manifest_sha256, digest(JSON.stringify(manifest)));
  writeFileSync(join(directory, rows[1][2]), 'tampered');
  const invalid = await analyze({ ...input, candidate, 'limine-set': directory }, deps);
  assert.equal(invalid.status, 2);
  assert.match(invalid.output.actions.find(entry => entry.kind === 'limine-update').package_set.reason, /SHA-256 mismatch/);
});

test('Limine reuse republishes only identical recipe inputs and leaves the original set unchanged', async t => {
  const { input, put, commit, root } = fixture(t);
  for (const path of limineRecipePaths) {
    put(`image/builder/${path}`, readFileSync(new URL(`../../../image/builder/${path}`, import.meta.url)));
  }
  const sourceRevision = commit('Add the Limine recipe');
  put('operations/other', 'unrelated change');
  const candidate = commit('Change unrelated code');
  const source = join(root, 'source');
  const dist = join(root, 'dist');
  const builder = join(input.checkout, 'image/builder');
  mkdirSync(source);
  const recipe = JSON.parse(readFileSync(join(builder, 'aur/limine-tools.json')));
  const rows = recipe.packages.map(({ name, aur_commit, upstream_commit }) =>
    [name, '1.0-1', `${name}-1.0-1-x86_64.pkg.tar.zst`, aur_commit, upstream_commit]);
  const hashes = {};
  for (const [name, , file] of rows) {
    writeFileSync(join(source, file), name);
    hashes[file] = digest(name);
  }
  const manifest = bindLiminePackageSet(buildLiminePackageManifest(recipe, rows, hashes),
    builder, sourceRevision, `sha256:${'a'.repeat(64)}`);
  const original = JSON.stringify(manifest);
  writeFileSync(join(source, 'packages.json'), original);
  const repo = repository(input.checkout);
  assert.equal((await inspectLimineSet(repo, candidate, source)).state, 'build-required');
  const target = await reuseLimineSet(repo, candidate, source, dist);
  try {
    assert.equal((await inspectLimineSet(repo, candidate, target)).state, 'verified');
    assert.equal(await reuseLimineSet(repo, candidate, source, dist), target);
    assert.equal(statSync(target).mode & 0o777, 0o555);
    assert.equal(readFileSync(join(source, 'packages.json'), 'utf8'), original);
    const published = JSON.parse(readFileSync(join(target, 'packages.json')));
    assert.deepEqual(published, { ...manifest, package_set: { ...manifest.package_set, revision: candidate } });
    for (const [, , file] of rows) assert.deepEqual(readFileSync(join(target, file)), readFileSync(join(source, file)));

    const otherDist = join(root, 'conflicting');
    const other = join(otherDist, 'limine', `${candidate}-${manifest.package_set.recipe_sha256}`);
    mkdirSync(other, { recursive: true });
    writeFileSync(join(other, 'keep'), 'existing');
    await assert.rejects(reuseLimineSet(repo, candidate, source, otherDist), /Refusing to replace/);
    assert.equal(readFileSync(join(other, 'keep'), 'utf8'), 'existing');

    put(`image/builder/${limineRecipePaths[0]}`, 'changed recipe');
    const changed = commit('Change a Limine recipe input');
    await assert.rejects(reuseLimineSet(repo, changed, source, dist), /candidate recipe/);
    writeFileSync(join(source, rows[0][2]), 'tampered');
    await assert.rejects(reuseLimineSet(repo, candidate, source, dist), /SHA-256 mismatch/);
    writeFileSync(join(source, rows[0][2]), rows[0][0]);
    rmSync(join(source, rows[1][2]));
    await assert.rejects(reuseLimineSet(repo, candidate, source, dist), /ENOENT/);
  } finally {
    chmodSync(target, 0o755);
  }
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
    ['checkupdates', []], ['pacman', ['-Dk']],
    ['pacman', ['-Sup', '--dbpath', database, '--logfile', '/dev/null', '--noconfirm', '--print-format', '%r %n %v %D']],
    ['pacman', ['-Qq', '--dbpath', database, '--logfile', '/dev/null']],
  ]);
  assert.deepEqual(successful.blockers, []);
  assert.equal(existsSync(dirname(database)), false);
  assert.equal(archPreflight(command => ({ status: command === 'checkupdates' ? 2 : 0, stdout: '' })).updates.length, 0);
  assert.equal(archPreflight(() => ({ error: { code: 'ENOENT' } })).available, false);
  assert.throws(() => archPreflight(() => ({ status: 1 })), /temporary Arch databases/);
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
