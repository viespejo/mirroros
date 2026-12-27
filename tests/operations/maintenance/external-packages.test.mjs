import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, globSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';
import { classifyPackages, makeDecisions } from '../../../operations/lib/maintenance/changes.mjs';
import { readChrome } from '../../../operations/lib/maintenance/main.mjs';
import { registryPath, resolveRegistry, validateRegistry } from '../../../operations/lib/maintenance/registry.mjs';
import { repository } from '../../../operations/lib/maintenance/revision.mjs';

const digest = 'a'.repeat(64);
const decision = {
  active: { exact: true }, candidate: 'B', range: { complete: true, changed: [] },
  arch: { available: true, blockers: [], updates: [] }, news: { available: true, items: [] },
  retirements: { complete: true }, bootLayout: 'systemd-boot',
};

function classify(previous, next, foreign) {
  return classifyPackages({ installed: foreign, foreign }, previous, next);
}

test('only approved recipe changes and explicit drift repairs enter configure', () => {
  const entry = name => ({ name, action: 'configure', identity: 'A', version: '1' });
  const previous = ['changed', 'drifted', 'stable'].map(entry);
  const next = [{ ...entry('changed'), identity: 'B' }, entry('drifted'), entry('stable')];
  const packages = classify(previous, next, [
    { name: 'changed', version: '1' }, { name: 'drifted', version: '2' },
    { name: 'stable', version: '1' }, { name: 'user-only', version: '1' },
  ]);
  const plan = makeDecisions({ ...decision, packages });
  assert.equal(plan.ready, false);
  assert.deepEqual(plan.risks.map(risk => risk.id), ['recipe-drift-drifted']);
  assert.deepEqual(plan.actions.find(action => action.kind === 'configure').packages, ['changed', 'drifted']);
  assert.deepEqual(packages.user_managed.map(entry => entry.name), ['user-only']);
  assert.equal(makeDecisions({ ...decision, packages, approvals: ['recipe-drift-drifted'] }).ready, true);
});

test('an installed-only recipe never becomes an installation when its recipe changes', () => {
  const previous = [{ name: 'optional', action: 'configure', scope: 'installed', identity: 'A', version: '1' }];
  const next = [{ ...previous[0], identity: 'B', version: '2' }];
  const absent = classify(previous, next, []);
  assert.equal(absent.mirroros_managed[0].applicable, false);
  assert.equal(absent.mirroros_managed[0].drifted, false);
  assert.deepEqual(makeDecisions({ ...decision, packages: absent }).actions.find(action => action.kind === 'configure').packages, []);
  const installed = classify(previous, next, [{ name: 'optional', version: '1' }]);
  assert.equal(installed.mirroros_managed[0].applicable, true);
  assert.deepEqual(makeDecisions({ ...decision, packages: installed }).actions.find(action => action.kind === 'configure').packages, ['optional']);
});

test('every local capability recipe is registered for maintenance', () => {
  const root = fileURLToPath(new URL('../../../', import.meta.url));
  const registry = JSON.parse(readFileSync(join(root, registryPath), 'utf8'));
  const entries = validateRegistry(registry, path => existsSync(join(root, path)));
  const recipes = globSync('capabilities/**/PKGBUILD', { cwd: root }).sort();
  assert.ok(recipes.length);
  assert.deepEqual(entries.map(({ source }) => source).filter(source => source.endsWith('/PKGBUILD')).sort(), recipes);
});

test('a Hyprland upgrade plans an approved rebuild of the Reel plugin, not of Reel', () => {
  const registry = JSON.parse(readFileSync(new URL(`../../../${registryPath}`, import.meta.url), 'utf8'));
  const repo = { has: () => true, read: (command, path) => command === 'ls-tree' ? 'tree'
    : path.endsWith(registryPath) ? JSON.stringify(registry) : 'pkgver=1\npkgrel=1\n' };
  const entries = resolveRegistry(repo, 'B').filter(({ name }) => name.startsWith('reel'));
  assert.deepEqual(entries.map(({ name }) => name), ['reel', 'reel-hyprland-plugin']);
  const packages = classify(entries, entries, entries.map(({ name }) => ({ name, version: '1-1' })));
  const plan = (name, approvals) => makeDecisions({ ...decision, packages, approvals,
    arch: { ...decision.arch, updates: [{ name, installed: '1', candidate: '2' }] } });
  const recipes = result => result.actions.find(action => action.kind === 'configure').packages;
  const pending = plan('hyprland', ['external-compatibility']);
  assert.deepEqual(recipes(pending), ['reel-hyprland-plugin']);
  assert.equal(pending.ready, false);
  assert.equal(plan('hyprland', ['external-compatibility', 'recipe-rebuild-reel-hyprland-plugin']).ready, true);
  assert.deepEqual(recipes(plan('ffmpeg', [])), []);
  const plugin = registry.packages.find(({ name }) => name === 'reel-hyprland-plugin');
  for (const rebuild_with of [[], 'hyprland', ['bad name']]) {
    assert.throws(() => validateRegistry({ schema_version: 1, packages: [{ ...plugin, rebuild_with }] },
      () => true), /Invalid rebuild trigger/);
  }
});

test('Omasnap rebuilds for build input changes, not Hyprland integration changes', t => {
  const root = mkdtempSync(join(tmpdir(), 'mirroros-omasnap-registry-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const git = (...args) => execFileSync('git', ['-C', root, ...args], { encoding: 'utf8' }).trim();
  git('init', '-q');
  function write(path, content) {
    mkdirSync(join(root, dirname(path)), { recursive: true });
    writeFileSync(join(root, path), content);
  }
  function commit() {
    git('add', '.');
    git('-c', 'user.name=Test', '-c', 'user.email=test@example.com', 'commit', '-qm', 'Fixture');
    return git('rev-parse', 'HEAD');
  }
  const registry = JSON.parse(readFileSync(new URL(`../../../${registryPath}`, import.meta.url), 'utf8'));
  const entry = registry.packages.find(({ name }) => name === 'omasnap');
  const recipeDir = dirname(entry.source);
  const builder = `${recipeDir}/build-omasnap`;
  const apply = `${entry.owner}/apply`;
  assert.deepEqual(entry.identity, [builder]);
  const writeRegistry = entry => write(registryPath, JSON.stringify({ schema_version: 1, packages: [entry] }));
  writeRegistry({ ...entry, identity: [recipeDir, apply] });
  write(entry.provenance, 'Provenance\n');
  write(entry.source, 'pkgver=1.26.2\npkgrel=4.4\n');
  write(builder, 'original builder\n');
  write(apply, 'original integration\n');
  const active = commit();
  write(apply, 'new window management integration\n');
  write(`${recipeDir}/screenshot-bindings.lua`, '-- new screenshot binding\n');
  const legacyCandidate = commit();
  writeRegistry(entry);
  const candidate = commit();
  write(builder, 'revised builder\n');
  const builderChange = commit();
  write(builder, 'original builder\n');
  write(entry.source, 'pkgver=1.26.2\npkgrel=4.4\n# Revised recipe\n');
  const recipeChange = commit();
  const repo = repository(root);
  const previous = resolveRegistry(repo, active);
  const rebuilds = (revision, installed = [{ name: 'omasnap', version: '1.26.2-4.4' }]) => {
    const packages = classify(previous, resolveRegistry(repo, revision), installed);
    return makeDecisions({ ...decision, packages }).actions.find(action => action.kind === 'configure').packages;
  };
  assert.deepEqual(rebuilds(legacyCandidate), []);
  assert.deepEqual(rebuilds(candidate), []);
  assert.deepEqual(rebuilds(builderChange), ['omasnap']);
  assert.deepEqual(rebuilds(recipeChange), ['omasnap']);
  assert.deepEqual(rebuilds(candidate, []), ['omasnap']);
});

test('Chrome inspection uses only the signed channel and a version comparison', () => {
  const calls = [];
  const run = (command, args) => {
    calls.push([command, args]);
    return { status: 0, stdout: command === 'vercmp' ? '1\n' : `123.0.0.0-1\t${digest}\tignored\n` };
  };
  assert.equal(readChrome(null, run), null);
  assert.deepEqual(readChrome('122.0.0.0-1.1', run), {
    state: 'update', installed: '122.0.0.0-1.1', version: '123.0.0.0-1.1', sha256: digest,
  });
  assert.deepEqual(calls, [
    ['/usr/share/mirroros/browser/chrome-channel', []], ['vercmp', ['123.0.0.0-1.1', '122.0.0.0-1.1']],
  ]);
  assert.deepEqual(readChrome('1', () => ({ status: 10 })), { state: 'unavailable' });
  assert.deepEqual(readChrome('1', () => ({ status: 11 })), { state: 'invalid' });
  assert.deepEqual(readChrome('1', () => ({ status: 0, stdout: 'malformed' })), { state: 'invalid' });
});

test('Chrome is pinned between Arch and configure, and failed checks authorize no update', () => {
  const input = { ...decision, packages: classify([], [], []) };
  const chrome = { state: 'update', installed: '122.0.0.0-1.1', version: '123.0.0.0-1.1', sha256: digest };
  const plan = makeDecisions({ ...input, chrome });
  assert.deepEqual(plan.actions.map(action => action.kind), ['arch-upgrade', 'chrome-update', 'configure', 'activate', 'verify']);
  assert.deepEqual(plan.actions[1], { kind: 'chrome-update', installed: chrome.installed, version: chrome.version, sha256: digest });
  for (const state of ['current', 'unavailable', 'invalid']) {
    const result = makeDecisions({ ...input, chrome: { state } });
    assert.equal(result.actions.some(action => action.kind === 'chrome-update'), false);
    assert.equal(result.ready, state === 'current');
  }
});
