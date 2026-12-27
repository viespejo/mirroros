import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';
import { classifyPackages } from '../../../../operations/lib/maintenance/changes.mjs';
import { registryPath, validateRegistry } from '../../../../operations/lib/maintenance/registry.mjs';

const root = new URL('../../../../', import.meta.url);
const registry = JSON.parse(readFileSync(new URL(registryPath, root)));
const exists = path => existsSync(new URL(path, root));

test('the registry has unique packages and valid owning source and identity paths', () => {
  const entries = validateRegistry(registry, exists);
  assert.deepEqual([...new Set(entries.map(entry => entry.action))].sort(), ['chrome', 'configure']);
  assert.ok(entries.some(entry => entry.name === 'omasnap'));
  assert.ok(entries.every(entry => entry.check.length > 1));
});

test('every governed external package has an entry for its update mechanism', () => {
  const packages = action => registry.packages.filter(entry => entry.action === action).map(entry => entry.name).sort();
  assert.deepEqual(packages('configure'), ['cliamp', 'heidisql-qt6-bin', 'hyprlock-mirroros', 'mirroros-kanata', 'neovim-remote', 'omasnap',
    'reel', 'reel-hyprland-plugin', 'sesh-bin', 'strata-bin']);
  assert.deepEqual(packages('chrome'), ['google-chrome']);
  // Recording installs its packages in one transaction from a names=(...) list instead of the shared helpers.
  for (const entry of registry.packages.filter(entry => entry.action === 'configure')) {
    assert.match(readFileSync(new URL(`${entry.owner}/apply`, root), 'utf8'),
      new RegExp(`^(?:cfg_local_package_(?:ensure|replace) |names=\\()(?:[^\\n]*[ (])?${entry.name}(?=[ )]|$)`, 'm'));
  }
});

test('the lock package is managed even if the installed revision did not register it', () => {
  const recipe = registry.packages.find(entry => entry.name === 'hyprlock-mirroros');
  assert.equal(recipe.owner, 'capabilities/desktop/lock');
  const installed = [{ name: recipe.name, version: '0.9.7-2.2' }];
  const result = classifyPackages({ installed, foreign: installed }, [], [recipe]);
  assert.equal(result.mirroros_managed[0].name, recipe.name);
  assert.deepEqual(result.user_managed, []);
});

test('invalid registry entries fail closed', () => {
  for (const change of [{ action: 'arbitrary' }, { action: 'limine', scope: 'boot-limine', drift: 'package-set' }, { source: '../escape' }, { check: ['sh', '-c', 'arg;action'] }]) {
    const entry = { ...registry.packages[0], ...change };
    assert.throws(() => validateRegistry({ schema_version: 1, packages: [entry] }, exists), /registry/i);
  }
  assert.throws(() => validateRegistry({ schema_version: 1, packages: [registry.packages[0], registry.packages[0]] }, exists), /duplicate/);
});

test('external change detection distinguishes identity changes, installed drift and user ownership', () => {
  const old = [{ name: 'recipe', action: 'configure', identity: 'A', version: '1' }, { name: 'old', action: 'configure' }];
  const next = [{ name: 'recipe', action: 'configure', identity: 'B', version: '2' }];
  const foreign = [{ name: 'recipe', version: '1' }, { name: 'other', version: '1' }, { name: 'old', version: '1' }];
  const result = classifyPackages({ installed: foreign, foreign }, old, next);
  assert.ok(result.mirroros_managed[0].changed);
  assert.ok(result.mirroros_managed[0].drifted);
  assert.deepEqual(result.retired, ['old']);
  assert.deepEqual(result.user_managed.map(entry => entry.name), ['other']);
});
