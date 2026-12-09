import { createHash } from 'node:crypto';
import { closeSync, copyFileSync, lstatSync, mkdirSync, mkdtempSync, openSync, readFileSync, readSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, isAbsolute, join, resolve } from 'node:path';
import { commitPattern, digest, execute, MaintenanceError } from './revision.mjs';

const locker = 'hyprlock-mirroros';
const namePattern = /^[a-z0-9@._+-]+$/;
const versionPattern = /^[a-zA-Z0-9][a-zA-Z0-9+.~:_-]*$/;
const archivePattern = /^[a-zA-Z0-9][a-zA-Z0-9@+.~:_-]*\.pkg\.tar\.zst$/;
const hashPattern = /^[0-9a-f]{64}$/;
const repos = new Set(['core', 'extra', 'multilib']);
const resolutionError = message => new MaintenanceError(message);
const textLines = text => text.trim().split('\n').map(line => line.trim()).filter(Boolean);

function regular(path) {
  if (!lstatSync(path).isFile()) throw resolutionError(`Expected a regular file: ${basename(path)}.`);
  return path;
}

function sha256(path) {
  const file = openSync(path, 'r');
  try {
    const hash = createHash('sha256');
    const buffer = Buffer.alloc(1024 * 1024);
    for (let count; (count = readSync(file, buffer)) !== 0;) hash.update(buffer.subarray(0, count));
    return hash.digest('hex');
  } finally { closeSync(file); }
}

export function resolvedTargets(text) {
  const targets = new Map();
  for (const line of textLines(text)) {
    if (/^(?:Resolving dependencies\.\.\.|Checking package conflicts\.\.\.|(?:Download Size|Installed Size|Size Delta):\s+-?\d+(?:\.\d+)? [A-Z]+)$/.test(line)) continue;
    if (line.startsWith('removing ')) throw resolutionError(`Removal is not permitted: ${line}.`);
    const row = /^installing (?:([^ /]+)\/([^ ]+)|(.+) \(([^ )]+)\)) \((?:([^ )]+) -> )?([^ )]+)\)$/.exec(line);
    if (!row) throw resolutionError(`Unrecognized pactrans output: ${line}.`);
    const [, repo, repoName, file, fileName, previous, version] = row;
    const installed = previous ?? null;
    const name = repoName ?? fileName;
    if (!namePattern.test(name) || (installed === null ? !repo : !versionPattern.test(installed)) || !versionPattern.test(version) ||
        (repo && !repos.has(repo)) || (file && !isAbsolute(file)) || targets.has(name)) {
      throw resolutionError(`Invalid or duplicate pactrans target: ${name}.`);
    }
    targets.set(name, { name, installed, version, repo, file });
  }
  if (!targets.size) throw resolutionError('pactrans returned no recognized targets.');
  return targets;
}

function output(run, command, args) {
  const result = run(command, args);
  if (result.status !== 0 || result.stderr?.trim()) {
    throw resolutionError(`${command} could not complete the review: ${result.stderr?.trim() || result.error?.code || 'unexpected status'}.`);
  }
  return result.stdout;
}

function officialArtifact(run, database, target) {
  const { name, version, repo } = target;
  const desc = output(run, 'bsdtar', ['-xOf', join(database, 'sync', `${repo}.db`), '--', `${name}-${version}/desc`]);
  const field = key => desc.match(new RegExp(`^%${key}%\\n([^\\n]+)$`, 'm'))?.[1];
  const file = field('FILENAME');
  const sha256 = field('SHA256SUM');
  const signature = field('PGPSIG');
  if (field('NAME') !== name || field('VERSION') !== version || !archivePattern.test(file ?? '') ||
      !hashPattern.test(sha256 ?? '') || !/^[a-zA-Z0-9+/]+={0,2}$/.test(signature ?? '') ||
      Buffer.from(signature, 'base64').toString('base64') !== signature) {
    throw resolutionError(`Incomplete official archive identity for ${repo}/${name}.`);
  }
  const dependencies = desc.match(/^%DEPENDS%\n([^\n]+(?:\n[^\n]+)*)/m)?.[1]?.split('\n') ?? [];
  return { file, sha256, signature, dependencies };
}

function reviewAdditions(run, database, transaction, official, installedBefore) {
  const inventory = new Set(textLines(installedBefore).map(line => line.split(/\s+/, 1)[0]));
  const additions = [...transaction.values()].filter(target => target.installed === null);
  if (transaction.size !== official.length + additions.length + 1 || additions.some(row => inventory.has(row.name))) {
    throw resolutionError('The joint resolver does not match the full reviewed Arch upgrade and installed inventory.');
  }
  const officialTargets = [...transaction.values()].filter(target => target.repo);
  const artifacts = new Map(officialTargets.map(row => [row.name, officialArtifact(run, database, row)]));
  const requiredBy = new Map(additions.map(row => [row.name, new Set()]));
  const visited = new Set();
  const queue = official.map(row => row.name);
  for (const name of queue) {
    if (visited.has(name)) continue;
    visited.add(name);
    for (const dependency of artifacts.get(name).dependencies) {
      const target = dependency.split(/[<>=]/, 1)[0];
      if (!requiredBy.has(target)) continue;
      requiredBy.get(target).add(name);
      if (!visited.has(target)) queue.push(target);
    }
  }
  if (additions.some(row => !visited.has(row.name))) {
    throw resolutionError('The joint resolver includes a new target without a provable required dependency chain.');
  }
  return additions.map(({ name, repo, version }) => {
    const { file, sha256 } = artifacts.get(name);
    return { name, repo, version, file, sha256, required_by: [...requiredBy.get(name)].sort() };
  });
}

function verifyOfficialSignature(run, keyring, path) {
  const result = run('gpg', ['--no-options', '--homedir', keyring, '--no-auto-key-retrieve', '--batch',
    '--status-fd', '1', '--verify', `${path}.sig`, path]);
  const status = result.stdout ?? '';
  if (result.status !== 0 || (status.match(/^\[GNUPG:\] VALIDSIG /gm) ?? []).length !== 1 ||
      (status.match(/^\[GNUPG:\] TRUST_/gm) ?? []).length !== 1 ||
      !/^\[GNUPG:\] TRUST_(?:FULLY|ULTIMATE)(?: |$)/m.test(status) ||
      /^\[GNUPG:\] (?:EXPSIG|EXPKEYSIG|REVKEYSIG|BADSIG|ERRSIG) /m.test(status)) {
    throw resolutionError(`No trusted Arch signature for ${basename(path)}.`);
  }
}

function privateConfig(run, directory) {
  const config = output(run, 'pacman-conf', []);
  const keys = [...config.matchAll(/^GPGDir = (\/[^\n]+)$/gm)];
  if (keys.length !== 1) throw resolutionError('Could not locate the configured pacman public keyring.');
  const keyring = join(directory, 'gnupg');
  const source = keys[0][1];
  return { keyring, source, config: config.replace(keys[0][0], `GPGDir = ${keyring}`) };
}

function exactDigest(path, expected) {
  const info = lstatSync(path, { throwIfNoEntry: false });
  return info?.isFile() && info.size > 0 && info.size <= 2_147_483_648 && sha256(path) === expected;
}

export function acquireOfficialArchive({ run, repo, file, sha256: expected, target, previous = [] }) {
  const caches = [...previous, ...textLines(output(run, 'pacman-conf', ['CacheDir']))];
  for (const cache of caches.filter(isAbsolute)) {
    const path = join(cache, file);
    if (!exactDigest(path, expected)) continue;
    copyFileSync(path, target);
    if (exactDigest(target, expected)) return;
    rmSync(target, { force: true });
  }
  const servers = textLines(output(run, 'pacman-conf', ['--repo', repo, 'Server']));
  for (const server of servers) {
    let url;
    try { url = new URL(`${server.replace(/\/+$/, '')}/${encodeURIComponent(file)}`); } catch { continue; }
    if (url.protocol !== 'https:' || url.username || url.password || url.search || url.hash || server.includes('$')) continue;
    const partial = `${target}.partial`;
    try {
      const download = run('curl', ['--disable', '--proto', '=https', '--proto-redir', '=https', '--max-redirs', '3',
        '--connect-timeout', '10', '--max-time', '160', '--max-filesize', '2147483648', '--fail', '--location',
        '--silent', '--show-error', '--output', partial, '--', url.href]);
      if (download.status === 0 && exactDigest(partial, expected)) {
        renameSync(partial, target);
        return;
      }
    } finally { rmSync(partial, { force: true }); }
  }
  throw resolutionError(`No configured HTTPS mirror or package cache supplied the reviewed bytes for ${repo}/${file}.`);
}

function reviewSync(run, database, scratch) {
  const names = textLines(output(run, 'pacman-conf', ['--repo-list']));
  if (!names.length || new Set(names).size !== names.length || names.some(name => !repos.has(name))) {
    throw resolutionError('The additions path requires only configured official repositories.');
  }
  mkdirSync(join(scratch, 'sync'), { mode: 0o700 });
  return names.sort().map(repo => {
    const input = join(database, 'sync', `${repo}.db`);
    const copy = join(scratch, 'sync', `${repo}.db`);
    if (lstatSync(regular(input)).size > 134_217_728) throw resolutionError(`The reviewed ${repo} database exceeds the runner limit.`);
    copyFileSync(input, copy);
    const sha256 = digest(readFileSync(copy));
    if (!exactDigest(input, sha256)) throw resolutionError(`The reviewed ${repo} database changed while being copied.`);
    return { repo, sha256 };
  });
}

function exactRows(text, pattern) {
  const rows = textLines(text).sort();
  if (!rows.length || new Set(rows).size !== rows.length || rows.some(row => !pattern.test(row))) {
    throw resolutionError('Could not establish the installed inventory or explicit package set.');
  }
  return `${rows.join('\n')}\n`;
}

function publishAdditions({ run, root, acquire, database, scratch, configuration, local, localFile, planned,
  candidate, manifestBytes, transaction, sync, inventory, explicit }) {
  mkdirSync(root, { recursive: true, mode: 0o700 });
  const previous = readdirSync(root, { withFileTypes: true }).filter(entry => entry.isDirectory() && /^set\.[A-Za-z0-9]+$/.test(entry.name))
    .map(entry => join(root, entry.name)).filter(path => lstatSync(join(path, 'hyprlock-set.json'), { throwIfNoEntry: false })?.isFile());
  const directory = mkdtempSync(join(root, 'set.'));
  let published = false;
  try {
    const packages = [{ name: locker, installed: planned.installed, version: planned.version, file: local.file,
      sha256: local.sha256, registry_identity: local.registry_identity, build_image: local.build_image }];
    copyFileSync(localFile, join(directory, local.file));
    const files = new Set([local.file]);
    for (const { name, installed, version, repo } of transaction.values()) {
      if (name === locker) continue;
      const { file, sha256, signature } = officialArtifact(run, database, { name, version, repo });
      if (files.has(file)) throw resolutionError(`Duplicate archive filename: ${file}.`);
      files.add(file);
      const path = join(directory, file);
      acquire({ run, repo, file, sha256, target: path, previous });
      if (!exactDigest(path, sha256)) throw resolutionError(`SHA-256 mismatch: ${file}.`);
      writeFileSync(`${path}.sig`, Buffer.from(signature, 'base64'), { flag: 'wx', mode: 0o600 });
      verifyOfficialSignature(run, configuration.keyring, path);
      rmSync(`${path}.sig`);
      packages.push({ name, installed, version, repo, file, sha256 });
    }
    mkdirSync(join(directory, 'sync'), { mode: 0o700 });
    for (const { repo, sha256 } of sync) {
      const path = join(directory, 'sync', `${repo}.db`);
      copyFileSync(join(scratch, 'sync', `${repo}.db`), path);
      if (!exactDigest(path, sha256) || !exactDigest(join(database, 'sync', `${repo}.db`), sha256)) {
        throw resolutionError(`The reviewed ${repo} database changed during preparation.`);
      }
    }
    const query = args => output(run, 'pacman', [...args, '--dbpath', database]);
    if (inventory !== exactRows(query(['-Q']), inventoryPattern) || explicit !== exactRows(query(['-Qqe']), namePattern)) {
      throw resolutionError('The installed inventory or explicit package set changed during preparation.');
    }
    writeFileSync(join(directory, 'hyprlock-set.json'), manifestBytes, { flag: 'wx', mode: 0o600 });
    published = true;
    return { state: 'prepared-additions', candidate, action: { kind: 'arch-upgrade-hyprlock-additions', directory,
      manifest_sha256: digest(manifestBytes), inventory_sha256: digest(inventory), explicit_sha256: digest(explicit), sync, packages } };
  } finally { if (!published) rmSync(directory, { recursive: true, force: true }); }
}

const inventoryPattern = /^[a-z0-9@._+-]+ [a-zA-Z0-9][a-zA-Z0-9+.~:_-]*$/;

function lockerManifest(directory, candidate, recipe) {
  const path = regular(join(directory, 'hyprlock-set.json'));
  if (lstatSync(path).size > 65536) throw resolutionError('Hyprlock archive manifest exceeds the runner limit.');
  const bytes = readFileSync(path);
  const manifest = JSON.parse(bytes);
  const local = manifest?.hyprlock;
  if (!commitPattern.test(candidate) || !recipe?.version || recipe.name !== locker || recipe.action !== 'configure' ||
      Object.keys(manifest ?? {}).sort().join(',') !== 'candidate,hyprlock,schema_version' ||
      Object.keys(local ?? {}).sort().join(',') !== 'build_image,file,registry_identity,sha256' ||
      manifest.schema_version !== 1 || manifest.candidate !== candidate || local?.registry_identity !== recipe.identity ||
      !archivePattern.test(local?.file ?? '') || !hashPattern.test(local?.sha256 ?? '') ||
      !/^sha256:[0-9a-f]{64}$/.test(local?.build_image ?? '')) {
    throw resolutionError('Hyprlock archive manifest does not bind the candidate and reviewed recipe.');
  }
  return { bytes, local };
}

export function reuseHyprlockLocker({ source, root, candidate, recipe, from = candidate, sourceRecipe = recipe, run = execute }) {
  if (!commitPattern.test(candidate) || !recipe?.version || recipe.name !== locker || recipe.action !== 'configure' ||
      !hashPattern.test(recipe.identity ?? '') || sourceRecipe?.identity !== recipe.identity || sourceRecipe.version !== recipe.version) {
    throw resolutionError('The source and target commits do not have the same reviewed Hyprlock recipe.');
  }
  const { bytes: sourceBytes, local } = lockerManifest(source, from, sourceRecipe);
  const bytes = from === candidate ? sourceBytes : Buffer.from(`${JSON.stringify({ schema_version: 1, candidate, hyprlock: local }, null, 2)}\n`);
  const archive = join(source, local.file);
  if (!exactDigest(archive, local.sha256)) throw resolutionError('The reviewed Hyprlock archive does not match its digest.');
  const info = output(run, 'bsdtar', ['-xOf', archive, '--', '.PKGINFO']);
  for (const [field, expected] of [['pkgname', locker], ['pkgver', recipe.version]]) {
    const rows = textLines(info).filter(row => row.startsWith(`${field} = `));
    if (rows.length !== 1 || rows[0] !== `${field} = ${expected}`) throw resolutionError('The reviewed Hyprlock archive has unexpected package metadata.');
  }
  mkdirSync(root, { recursive: true, mode: 0o700 });
  const target = join(root, candidate);
  function existing() {
    const present = lstatSync(target, { throwIfNoEntry: false });
    if (!present) return false;
    if (present.isDirectory()) {
      const published = lockerManifest(target, candidate, recipe);
      if (published.bytes.equals(bytes) && exactDigest(join(target, local.file), local.sha256)) return true;
    }
    throw resolutionError('A different reviewed Hyprlock replacement is already published for this candidate.');
  }
  if (existing()) return target;
  const staging = mkdtempSync(join(root, '.publish.'));
  try {
    copyFileSync(archive, join(staging, local.file));
    if (!exactDigest(join(staging, local.file), local.sha256)) throw resolutionError('The reviewed Hyprlock archive changed during publication.');
    writeFileSync(join(staging, 'hyprlock-set.json'), bytes, { flag: 'wx', mode: 0o600 });
    try { renameSync(staging, target); }
    catch (error) { if (!['EEXIST', 'ENOTEMPTY'].includes(error.code) || !existing()) throw error; }
    return target;
  } finally { rmSync(staging, { recursive: true, force: true }); }
}

export function inspectHyprlockSet({ directory, candidate, recipe, database, updates, prepare, run = execute }) {
  if (!recipe?.version || recipe.name !== locker || recipe.action !== 'configure') {
    return { state: 'blocked', detail: 'The candidate does not define the governed Hyprlock recipe.' };
  }
  const scratch = mkdtempSync(join(tmpdir(), 'mirroros-hyprlock-'));
  try {
    const source = resolve(directory);
    const { bytes: manifestBytes, local } = lockerManifest(source, candidate, recipe);
    const configuration = privateConfig(run, scratch);
    mkdirSync(configuration.keyring, { mode: 0o700 });
    for (const file of ['pubring.gpg', 'pubring.kbx', 'trustdb.gpg']) {
      try { copyFileSync(join(configuration.source, file), join(configuration.keyring, file)); }
      catch (error) { if (error.code !== 'ENOENT') throw error; }
    }
    const config = join(scratch, 'pacman.conf');
    writeFileSync(config, configuration.config, { mode: 0o600 });
    const args = ['--print-only', '--no-confirm', `--dbpath=${database}`, `--config=${config}`, '--logfile=/dev/null',
      '--resolve-conflicts=none', '--resolve-replacements=all', '--skip-unresolvable=no', '--import-pgp-keys=no'];
    const installedBefore = output(run, 'pacman', ['-Q', '--dbpath', database]);
    const explicit = prepare ? exactRows(output(run, 'pacman', ['-Qqe', '--dbpath', database]), namePattern) : null;
    const sync = prepare ? reviewSync(run, database, scratch) : null;
    const baseline = run('pactrans', [...args, '--sysupgrade'], { input: '' });
    if (baseline.error?.code === 'ENOENT') throw resolutionError('pactrans is unavailable; the review requires pacutils.');
    const diagnostic = textLines(baseline.stderr ?? '').filter(line => /^error:/.test(line));
    if (baseline.status !== 1 || diagnostic.length !== 1 ||
        !/^error: missing dependency 'libhyprgraphics\.so=\d+-64' for package 'hyprlock-mirroros'$/.test(diagnostic[0])) {
      throw resolutionError('The official-only resolver did not prove the isolated Hyprlock ABI blocker.');
    }
    function stage(file, expected) {
      const target = join(scratch, file);
      copyFileSync(regular(join(source, file)), target);
      if (sha256(target) !== expected) throw resolutionError(`SHA-256 mismatch: ${file}.`);
      return target;
    }
    const localFile = stage(local.file, local.sha256);
    const transaction = resolvedTargets(output(run, 'pactrans', [...args, '--sysupgrade', '--file', localFile]));
    const planned = transaction.get(locker);
    if (planned?.file !== localFile || planned.version !== recipe.version || planned.installed === planned.version) {
      throw resolutionError('The resolved Hyprlock archive does not match the candidate version and installed replacement.');
    }
    const official = updates.map(({ name, installed, candidate: version }) => ({ name, installed, version }));
    if (!official.length || official.some(row => {
      const target = transaction.get(row.name);
      return !target?.repo || target.installed !== row.installed || target.version !== row.version;
    })) throw resolutionError('The joint resolver does not match the full reviewed Arch upgrade.');
    if (transaction.size !== official.length + 1) {
      const additions = reviewAdditions(run, database, transaction, official, installedBefore);
      if (output(run, 'pacman', ['-Q', '--dbpath', database]) !== installedBefore) {
        throw resolutionError('The installed package inventory changed during the review.');
      }
      if (prepare) {
        const prepared = publishAdditions({ ...prepare, acquire: prepare.acquire ?? acquireOfficialArchive,
          run, database, scratch, configuration, local, localFile, planned, candidate, manifestBytes, transaction, sync,
          inventory: exactRows(installedBefore, inventoryPattern), explicit });
        return { ...prepared, additions };
      }
      return { state: 'additions-blocked', candidate, manifest_sha256: digest(manifestBytes), additions,
        detail: 'The joint resolver requires new official dependencies. The available runner action does not support additions; this diagnostic does not verify their archives or authorize installation.' };
    }
    const files = new Set([local.file]);
    const paths = new Map([[locker, localFile]]);
    const packages = [{ name: locker, installed: planned.installed, version: planned.version, file: local.file,
      sha256: local.sha256, registry_identity: recipe.identity, build_image: local.build_image }];
    for (const row of official) {
      const target = transaction.get(row.name);
      const { file, sha256, signature } = officialArtifact(run, database, target);
      if (files.has(file)) throw resolutionError(`Duplicate archive filename: ${file}.`);
      files.add(file);
      const path = stage(file, sha256);
      writeFileSync(`${path}.sig`, Buffer.from(signature, 'base64'), { flag: 'wx' });
      verifyOfficialSignature(run, configuration.keyring, path);
      paths.set(row.name, path);
      packages.push({ ...row, repo: target.repo, file, sha256 });
    }
    const archived = resolvedTargets(output(run, 'pactrans', [...args, '--file', ...paths.values()]));
    if (archived.size !== transaction.size || [...transaction.values()].some(row => {
      const target = archived.get(row.name);
      return target?.file !== paths.get(row.name) || target.installed !== row.installed || target.version !== row.version;
    })) throw resolutionError('The exact local archives resolve to a different transaction.');
    if (output(run, 'pacman', ['-Q', '--dbpath', database]) !== installedBefore) {
      throw resolutionError('The installed package inventory changed during the review.');
    }
    return { state: 'resolved', candidate, manifest_sha256: digest(manifestBytes), packages };
  } catch (error) {
    return { state: 'blocked', detail: error.message };
  } finally { rmSync(scratch, { recursive: true, force: true }); }
}
