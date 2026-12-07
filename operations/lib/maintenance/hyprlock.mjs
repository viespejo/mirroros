import { createHash } from 'node:crypto';
import { closeSync, copyFileSync, lstatSync, mkdirSync, mkdtempSync, openSync, readFileSync, readSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, isAbsolute, join, resolve } from 'node:path';
import { digest, execute, MaintenanceError } from './revision.mjs';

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
    const row = /^installing (?:([^ /]+)\/([^ ]+)|(.+) \(([^ )]+)\)) \(([^ )]+) -> ([^ )]+)\)$/.exec(line);
    if (!row) throw resolutionError(`New target or unrecognized pactrans output: ${line}.`);
    const [, repo, repoName, file, fileName, installed, version] = row;
    const name = repoName ?? fileName;
    if (!namePattern.test(name) || !versionPattern.test(installed) || !versionPattern.test(version) ||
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
  return { file, sha256, signature };
}

function verifyOfficialSignature(run, keyring, path) {
  const result = run('gpg', ['--no-options', '--homedir', keyring, '--no-auto-key-retrieve', '--batch',
    '--status-fd', '1', '--verify', `${path}.sig`, path]);
  const status = result.stdout ?? '';
  if (result.status !== 0 || !/^\[GNUPG:\] VALIDSIG /m.test(status) ||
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

export function inspectHyprlockSet({ directory, candidate, recipe, database, updates, run = execute }) {
  if (!recipe?.version || recipe.name !== locker || recipe.action !== 'configure') {
    return { state: 'blocked', detail: 'The candidate does not define the governed Hyprlock recipe.' };
  }
  const scratch = mkdtempSync(join(tmpdir(), 'mirroros-hyprlock-'));
  try {
    const source = resolve(directory);
    const manifestBytes = readFileSync(regular(join(source, 'hyprlock-set.json')));
    const manifest = JSON.parse(manifestBytes);
    const local = manifest?.hyprlock;
    if (manifest?.schema_version !== 1 || manifest.candidate !== candidate || local?.registry_identity !== recipe.identity ||
        !archivePattern.test(local?.file ?? '') || !hashPattern.test(local?.sha256 ?? '') ||
        !/^sha256:[0-9a-f]{64}$/.test(local?.build_image ?? '')) {
      throw resolutionError('Hyprlock archive manifest does not bind the candidate and reviewed recipe.');
    }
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
    if (!official.length || transaction.size !== official.length + 1 || official.some(row => {
      const target = transaction.get(row.name);
      return !target?.repo || target.installed !== row.installed || target.version !== row.version;
    })) throw resolutionError('The joint resolver does not match the full reviewed Arch upgrade.');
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
