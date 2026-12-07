#!/usr/bin/env node
import { createHash } from 'node:crypto';
import { createReadStream, lstatSync, readFileSync, readdirSync, writeFileSync, chmodSync, statSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import {
  bindLiminePackageSet,
  buildArtifactMetadata,
  buildExecutionResult,
  buildLiminePackageManifest,
  ContractError,
  limineBuildArguments,
  validateBundle,
} from './lib/build-documents-core.mjs';

const usage = 'Usage: build-documents.mjs write-metadata --input FILE --output FILE | write-result --input FILE --output FILE | validate-bundle --metadata FILE --iso FILE --manifest FILE --checksums FILE | read-recipe --input FILE | write-package-manifest --recipe FILE --directory DIR --output FILE';

function parseOptions(arguments_, allowed) {
  const options = {};
  for (let index = 0; index < arguments_.length; index += 2) {
    const name = arguments_[index];
    const value = arguments_[index + 1];
    if (!allowed.includes(name) || !value || value.startsWith('--') || options[name]) {
      throw new ContractError(`invalid arguments\n${usage}`);
    }
    options[name] = value;
  }
  if (Object.keys(options).length !== allowed.length || allowed.some(name => !options[name])) {
    throw new ContractError(`missing required arguments\n${usage}`);
  }
  return options;
}

function readJson(path) {
  return JSON.parse(readFileSync(path, 'utf8'));
}

function writeJson(path, document) {
  writeFileSync(path, `${JSON.stringify(document, null, 2)}\n`, { mode: 0o600 });
  chmodSync(path, 0o600);
}

async function sha256File(path) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest('hex');
}

async function run(arguments_) {
  const [command, ...rest] = arguments_;
  if (command === 'write-metadata' || command === 'write-result') {
    const options = parseOptions(rest, ['--input', '--output']);
    if (resolve(options['--input']) === resolve(options['--output'])) {
      throw new ContractError('input and output paths must differ');
    }
    const input = readJson(options['--input']);
    const document = command === 'write-metadata'
      ? buildArtifactMetadata(input)
      : buildExecutionResult(input);
    writeJson(options['--output'], document);
    return 0;
  }

  if (command === 'read-recipe') {
    const options = parseOptions(rest, ['--input']);
    const arguments_ = limineBuildArguments(readJson(options['--input']));
    process.stdout.write(arguments_.map(argument => `${argument}\0`).join(''));
    return 0;
  }

  if (command === 'write-package-manifest') {
    const binding = rest.includes('--revision') || rest.includes('--image-digest');
    const options = parseOptions(rest, ['--recipe', '--directory', '--output', ...(binding ? ['--revision', '--image-digest'] : [])]);
    const recipe = readJson(options['--recipe']);
    const rows = readFileSync(join(options['--directory'], 'packages.tsv'), 'utf8')
      .split('\n')
      .filter(line => line.length > 0)
      .map(line => line.split('\t'));
    const hashes = {};
    for (const row of rows) {
      const file = row[2];
      if (typeof file !== 'string' || file !== basename(file)) throw new ContractError('malformed build record');
      const path = join(options['--directory'], file);
      if (!lstatSync(path).isFile()) throw new ContractError('package artifact must be a regular file');
      hashes[file] = await sha256File(path);
    }
    const manifest = buildLiminePackageManifest(recipe, rows, hashes);
    writeJson(options['--output'], binding ? bindLiminePackageSet(manifest, dirname(dirname(options['--recipe'])),
      options['--revision'], options['--image-digest']) : manifest);
    return 0;
  }

  if (command === 'limine-set-key') {
    const options = parseOptions(rest, ['--recipe', '--revision']);
    const { package_set: set } = bindLiminePackageSet({}, dirname(dirname(options['--recipe'])),
      options['--revision'], `sha256:${'0'.repeat(64)}`);
    process.stdout.write(`${set.revision}-${set.recipe_sha256}\n`);
    return 0;
  }

  if (command === 'verify-limine-set') {
    const options = parseOptions(rest, ['--recipe', '--directory', '--revision']);
    const directory = options['--directory'];
    const path = join(directory, 'packages.json');
    if (!lstatSync(path).isFile()) throw new ContractError('expected a regular package manifest');
    const manifest = readJson(path);
    const recipe = readJson(options['--recipe']);
    const hashes = {};
    const rows = manifest.packages.map(({ name, version, file, aur_commit, upstream_commit }) => {
      if (!/^[A-Za-z0-9@._+-]+\.pkg\.tar\.zst$/.test(file)) throw new ContractError('unsafe package filename');
      return [name, version, file, aur_commit, upstream_commit];
    });
    if (readdirSync(directory).sort().join('\n') !== ['packages.json', ...rows.map(row => row[2])].sort().join('\n')) {
      throw new ContractError('unexpected package set contents');
    }
    for (const [, , file] of rows) {
      const artifact = join(directory, file);
      if (!lstatSync(artifact).isFile()) throw new ContractError('expected a regular package artifact');
      hashes[file] = await sha256File(artifact);
    }
    const expected = bindLiminePackageSet(buildLiminePackageManifest(recipe, rows, hashes), dirname(dirname(options['--recipe'])),
      options['--revision'], manifest.package_set?.provenance?.image_digest);
    if (JSON.stringify(expected) !== JSON.stringify(manifest)) throw new ContractError('package set does not match recipe or manifest');
    process.stdout.write(`${await sha256File(path)}\n`);
    return 0;
  }

  if (command === 'validate-bundle') {
    const options = parseOptions(rest, ['--metadata', '--iso', '--manifest', '--checksums']);
    const metadataBytes = readFileSync(options['--metadata']);
    const metadata = JSON.parse(metadataBytes.toString('utf8'));
    const manifestStat = statSync(options['--manifest']);
    const isoStat = statSync(options['--iso']);
    const errors = validateBundle(metadata, {
      iso: {
        name: basename(options['--iso']),
        size_bytes: isoStat.size,
        sha256: await sha256File(options['--iso']),
      },
      metadata: {
        name: basename(options['--metadata']),
        sha256: createHash('sha256').update(metadataBytes).digest('hex'),
      },
      package_manifest: {
        name: basename(options['--manifest']),
        sha256: await sha256File(options['--manifest']),
      },
      sha256sums: readFileSync(options['--checksums'], 'utf8'),
    });
    if (errors.length > 0) throw new ContractError(errors);
    process.stdout.write('Bundle contract valid.\n');
    return 0;
  }

  throw new ContractError(`unknown subcommand\n${usage}`);
}

try {
  process.exitCode = await run(process.argv.slice(2));
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`build-documents: ${message}\n`);
  process.exitCode = 6;
}
