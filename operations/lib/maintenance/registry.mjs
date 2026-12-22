import { digest, MaintenanceError } from './revision.mjs';

export const registryPath = 'capabilities/system/maintenance/external-packages.json';
const driftKinds = { configure: 'recipe-version', chrome: 'signed-channel', limine: 'package-set' };
const scopes = { configure: ['configured', 'installed'], chrome: ['installed'], limine: ['boot-limine'] };
export const packageScope = entry => Object.hasOwn(entry, 'scope') ? entry.scope : scopes[entry.action]?.[0];
const packageName = /^[a-z0-9@._+-]+$/;
const pathPattern = /^(?:[a-zA-Z0-9_.+-]+\/)*[a-zA-Z0-9_.+-]+$/;
const safePath = path => typeof path === 'string' && pathPattern.test(path) &&
  !path.split('/').some(part => part === '.' || part === '..');

export function validateRegistry(registry, hasPath) {
  const seen = new Set();
  if (registry?.schema_version !== 1 || !Array.isArray(registry.packages)) {
    throw new MaintenanceError('Unsupported external package registry.');
  }
  for (const entry of registry.packages) {
    if (!entry || typeof entry.name !== 'string' || !packageName.test(entry.name) || seen.has(entry.name) ||
        !Object.hasOwn(driftKinds, entry.action) || driftKinds[entry.action] !== entry.drift ||
        !scopes[entry.action].includes(packageScope(entry)) || !Array.isArray(entry.identity) || !entry.identity.length || !Array.isArray(entry.check) ||
        !entry.check.length || !packageName.test(entry.check[0]) ||
        entry.check.some(arg => typeof arg !== 'string' || !/^[a-zA-Z0-9@._+-]+$/.test(arg))) {
      throw new MaintenanceError('Invalid or duplicate external package registry entry.');
    }
    if (Object.hasOwn(entry, 'rebuild_with') && (entry.action !== 'configure' || !Array.isArray(entry.rebuild_with) ||
        !entry.rebuild_with.length || entry.rebuild_with.some(name => typeof name !== 'string' || !packageName.test(name)))) {
      throw new MaintenanceError(`Invalid rebuild trigger for ${entry.name}.`);
    }
    for (const path of [entry.owner, entry.source, entry.provenance, ...entry.identity]) {
      if (!safePath(path) || !hasPath(path)) throw new MaintenanceError(`Invalid registry path for ${entry.name}: ${path}`);
    }
    if (!entry.source.startsWith(`${entry.owner}/`) ||
        !(entry.provenance.startsWith(`${entry.owner}/`) ||
          (entry.action === 'limine' && entry.provenance.startsWith('docs/adr/')))) {
      throw new MaintenanceError(`Source or provenance is outside the owner for ${entry.name}.`);
    }
    seen.add(entry.name);
  }
  return registry.packages;
}

function identityPaths(entry) {
  const omasnap = 'capabilities/desktop/compositor/providers/hyprland/omasnap';
  const paths = [...new Set([entry.source, ...entry.identity])].sort();
  // Compare the historical Omasnap registration using its actual build inputs.
  if (entry.name === 'omasnap' && entry.action === 'configure' && entry.source === `${omasnap}/PKGBUILD` &&
      paths.length === 3 && paths[0] === 'capabilities/desktop/compositor/providers/hyprland/apply' &&
      paths[1] === omasnap) {
    return [entry.source, `${omasnap}/build-omasnap`];
  }
  return paths;
}

export function resolveRegistry(repo, commit, fallback, { required = false } = {}) {
  const exists = repo.has(commit, registryPath);
  if (required && !exists) throw new MaintenanceError('The candidate lacks a maintenance registry.');
  const registry = exists ? JSON.parse(repo.read('show', `${commit}:${registryPath}`)) : fallback;
  const entries = exists ? validateRegistry(registry, path => repo.has(commit, path)) : registry.packages;
  return entries.filter(entry => repo.has(commit, entry.source)).map(entry => {
    const paths = identityPaths(entry);
    const tree = repo.read('ls-tree', '-z', commit, '--', ...paths);
    const recipe = entry.action === 'configure' ? repo.read('show', `${commit}:${entry.source}`) : '';
    const literal = key => recipe.match(new RegExp(`^${key}=['"]?([a-zA-Z0-9_.+]+)['"]?$`, 'm'))?.[1];
    const version = literal('pkgver') && literal('pkgrel')
      ? `${literal('epoch') ? `${literal('epoch')}:` : ''}${literal('pkgver')}-${literal('pkgrel')}` : null;
    return { name: entry.name, action: entry.action, scope: packageScope(entry), identity: digest(tree), version,
      ...(entry.rebuild_with ? { rebuild_with: entry.rebuild_with } : {}) };
  });
}
