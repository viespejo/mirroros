import { createHash } from 'node:crypto';
import { chmodSync, copyFileSync, createReadStream, lstatSync, mkdirSync, mkdtempSync, readFileSync, readdirSync,
  realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { commitPattern, createRun, digest, MaintenanceError, repository, stageCandidate, validateCandidate } from './revision.mjs';

// Keep this v1 identity in sync with the builder and the privileged Bash verifier.
const paths = [
  'arch-image-signature.conf',
  'aur/limine-tools.json',
  'aur/limine-mkinitcpio-hook.verification-metadata.xml',
  'aur/limine-snapper-sync.verification-metadata.xml',
  'build-documents.mjs',
  'lib/aur-build.sh',
  'lib/build-documents-core.mjs',
  'lib/container.sh',
];
const names = ['limine-mkinitcpio-hook', 'limine-snapper-sync'];
const sha256 = /^[a-f0-9]{64}$/;
const maxPackageBytes = 134217728;
const hasKeys = (value, keys) => value && Object.keys(value).sort().join(',') === keys;

async function readLimineSet(repo, candidate, supplied, reuse = false) {
  try {
    const directory = realpathSync(resolve(supplied));
    if (!lstatSync(directory).isDirectory() || /[\x00-\x1f\x7f]/.test(directory)) throw new Error('Invalid set directory.');
    const recipeHash = digest(`mirroros-limine-package-set-v1\n${paths.map(path =>
      `${digest(repo.read('show', `${candidate}:image/builder/${path}`))}  ${path}\n`).join('')}`);
    const recipe = JSON.parse(repo.read('show', `${candidate}:image/builder/aur/limine-tools.json`));
    const path = join(directory, 'packages.json');
    const stat = lstatSync(path);
    if (!stat.isFile() || stat.size > 1048576) throw new Error('Invalid package manifest file.');
    const bytes = readFileSync(path);
    const manifest = JSON.parse(bytes);
    const set = manifest.package_set;
    if (!hasKeys(manifest, 'package_set,packages,schema_version') ||
        !hasKeys(set, 'provenance,recipe_sha256,revision,schema_version') ||
        !hasKeys(set.provenance, 'builder,image_digest') ||
        manifest.schema_version !== 1 || set.schema_version !== 1 || typeof set.revision !== 'string' ||
        !commitPattern.test(set.revision) || (!reuse && set.revision !== candidate) || set.recipe_sha256 !== recipeHash ||
        set.provenance?.builder !== 'rootless-podman' ||
        !/^sha256:[a-f0-9]{64}$/.test(set.provenance.image_digest) || !Array.isArray(manifest.packages) ||
        manifest.packages.length !== names.length ||
        recipe.schema_version !== 1 || recipe.package_set_version !== 1 ||
        recipe.packages?.length !== names.length) throw new Error('The manifest does not describe the candidate recipe.');
    const files = ['packages.json'];
    for (const [index, entry] of manifest.packages.entries()) {
      const expected = recipe.packages[index];
      if (!hasKeys(entry, 'aur_commit,file,name,sha256,upstream_commit,version') ||
          entry.name !== names[index] || entry.name !== expected.name || entry.aur_commit !== expected.aur_commit ||
          entry.upstream_commit !== expected.upstream_commit || typeof entry.version !== 'string' ||
          !/^[A-Za-z0-9@._+:-]+$/.test(entry.version) ||
          typeof entry.file !== 'string' || !/^[A-Za-z0-9@._+-]+\.pkg\.tar\.zst$/.test(entry.file) ||
          !entry.file.startsWith(`${entry.name}-`) || typeof entry.sha256 !== 'string' || !sha256.test(entry.sha256) ||
          files.includes(entry.file)) throw new Error('Unexpected package manifest entry.');
      const artifact = join(directory, entry.file);
      const info = lstatSync(artifact);
      if (!info.isFile() || info.size === 0 || info.size > maxPackageBytes) throw new Error('Invalid package artifact.');
      const hash = createHash('sha256');
      for await (const chunk of createReadStream(artifact)) hash.update(chunk);
      if (hash.digest('hex') !== entry.sha256) throw new Error('Package artifact SHA-256 mismatch.');
      files.push(entry.file);
    }
    if (JSON.stringify(files.sort()) !== JSON.stringify(readdirSync(directory).sort())) throw new Error('Unexpected set files.');
    return { result: { state: 'verified', directory, manifest_sha256: digest(bytes), recipe_sha256: recipeHash,
      packages: manifest.packages.map(({ name, version }) => ({ name, version })) }, manifest, bytes };
  } catch (error) {
    return { result: { state: 'build-required', reason: error.message } };
  }
}

export async function inspectLimineSet(repo, candidate, supplied) {
  if (!supplied) return { state: 'build-required' };
  const { result } = await readLimineSet(repo, candidate, supplied);
  return result;
}

export async function reuseLimineSet(repo, candidate, supplied, dist) {
  const { result, manifest, bytes } = await readLimineSet(repo, candidate, supplied, true);
  if (!manifest) throw new MaintenanceError(`Cannot reuse the Limine package set: ${result.reason}`, 2);
  const directory = resolve(dist, 'limine');
  const target = join(directory, `${candidate}-${result.recipe_sha256}`);
  const newManifest = { ...manifest, package_set: { ...manifest.package_set, revision: candidate } };
  const content = manifest.package_set.revision === candidate ? bytes : `${JSON.stringify(newManifest, null, 2)}\n`;
  const expected = digest(content);
  mkdirSync(directory, { recursive: true });

  async function checkPublished() {
    const present = lstatSync(target, { throwIfNoEntry: false });
    if (!present) return false;
    if (present.isDirectory()) {
      const verified = await inspectLimineSet(repo, candidate, target);
      if (verified.manifest_sha256 === expected) return true;
    }
    throw new MaintenanceError(`Refusing to replace an existing Limine package set: ${target}`, 2);
  }

  if (await checkPublished()) return target;
  const temporary = mkdtempSync(join(directory, '.publish.'));
  try {
    for (const { file } of manifest.packages) {
      copyFileSync(join(result.directory, file), join(temporary, file));
      chmodSync(join(temporary, file), 0o444);
    }
    writeFileSync(join(temporary, 'packages.json'), content, { mode: 0o444, flag: 'wx' });
    const verified = await inspectLimineSet(repo, candidate, temporary);
    if (verified.manifest_sha256 !== expected) {
      throw new MaintenanceError('Copied Limine package set failed verification.', 2);
    }
    chmodSync(temporary, 0o555);
    try {
      renameSync(temporary, target);
    } catch (error) {
      if (!['EEXIST', 'ENOTEMPTY'].includes(error.code) || !await checkPublished()) throw error;
    }
  } finally {
    if (lstatSync(temporary, { throwIfNoEntry: false })) {
      chmodSync(temporary, 0o700);
      rmSync(temporary, { recursive: true, force: true });
    }
  }
  return target;
}

export async function buildLimineSet(input, cache) {
  const repo = repository(input.checkout);
  validateCandidate(repo, input.candidate, true);
  const dist = resolve(input.checkout, 'dist');
  if (input['reuse-set'] !== undefined) {
    if (!input['reuse-set']) throw new MaintenanceError('Specify the trusted source directory with --reuse-set.', 2);
    process.stdout.write(`${await reuseLimineSet(repo, input.candidate, input['reuse-set'], dist)}\n`);
    return;
  }
  const run = createRun(resolve(cache));
  try {
    const staged = stageCandidate(repo, input.candidate, run.directory);
    const library = join(staged.directory, 'image/builder/lib/container.sh');
    const result = spawnSync('/usr/bin/bash', ['-euo', 'pipefail', '-c',
      'source "$1"; container_limine_only "$2" "$3"', 'mirroros-limine-build', library, input.candidate, dist],
    { stdio: 'inherit' });
    if (result.status !== 0) throw new MaintenanceError('Could not build the candidate Limine package set.', result.status === 2 ? 2 : 5);
  } finally {
    rmSync(run.directory, { recursive: true, force: true });
  }
}
