import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import test from 'node:test';
import { acquireOfficialArchive, inspectHyprlockSet, resolvedTargets, reuseHyprlockLocker } from '../../../operations/lib/maintenance/hyprlock.mjs';
import { digest } from '../../../operations/lib/maintenance/revision.mjs';

const locker = 'hyprlock-mirroros';
const blocker = "error: missing dependency 'libhyprgraphics.so=6-64' for package 'hyprlock-mirroros'";
const progress = 'Resolving dependencies...\nChecking package conflicts...\n';
const summary = '\nDownload Size:    0.00 B\nInstalled Size:   789.99 M\nSize Delta:       -11.81 M\n';
const success = (stdout = '') => ({ status: 0, stdout, stderr: '' });

function fixture(t, changes = {}) {
  const directory = mkdtempSync(join(tmpdir(), 'mirroros-hyprlock-test-'));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const candidate = 'a'.repeat(40);
  const recipe = { name: locker, action: 'configure', identity: 'b'.repeat(64), version: '0.9.7-2.3' };
  const localFile = `${locker}-${recipe.version}-x86_64.pkg.tar.zst`;
  const officialFile = 'hyprgraphics-0.8.0-1-x86_64.pkg.tar.zst';
  const keyring = join(directory, 'keys');
  mkdirSync(keyring);
  writeFileSync(join(keyring, 'pubring.gpg'), 'test public ring');
  writeFileSync(join(keyring, 'trustdb.gpg'), 'test trust database');
  writeFileSync(join(directory, localFile), 'local');
  writeFileSync(join(directory, officialFile), 'official');
  const manifest = { schema_version: 1, candidate, hyprlock: {
    file: localFile, sha256: digest('local'), registry_identity: recipe.identity, build_image: `sha256:${'c'.repeat(64)}`,
  } };
  writeFileSync(join(directory, 'hyprlock-set.json'), JSON.stringify(manifest));
  const updates = [{ name: 'hyprgraphics', installed: '0.7.0-1', candidate: '0.8.0-1' }];
  const database = join(directory, 'temp-db');
  mkdirSync(join(database, 'sync'), { recursive: true });
  writeFileSync(join(database, 'sync', 'core.db'), 'core database fixture');
  writeFileSync(join(database, 'sync', 'extra.db'), 'extra database fixture');
  const calls = [];
  function run(command, args) {
    calls.push([command, args]);
    if (command === 'pacman-conf') return args[0] === '--repo-list' ? success('core\nextra\n') : success(`[options]\nGPGDir = ${keyring}\n`);
    if (command === 'pacman') return args[0] === '-Qqe' ? success('hyprlock-mirroros\n')
      : success(`hyprgraphics 0.7.0-1\nhyprlock-mirroros 0.9.7-2.2\n${changes.installed ?? ''}`);
    if (command === 'bsdtar') {
      const metadata = {
        'hyprgraphics-0.8.0-1/desc': ['hyprgraphics', '0.8.0-1', 'extra', officialFile, changes.dependencies],
        'librist-0.2.20-1/desc': ['librist', '0.2.20-1', 'extra', 'librist-0.2.20-1-x86_64.pkg.tar.zst', 'cjson>=1.7'],
        'cjson-1.7.19-1/desc': ['cjson', '1.7.19-1', 'core', 'cjson-1.7.19-1-x86_64.pkg.tar.zst'],
      };
      const [name, version, repo, file, dependencies] = metadata[args.at(-1)];
      assert.deepEqual(args, ['-xOf', join(database, 'sync', `${repo}.db`), '--', `${name}-${version}/desc`]);
      return success(`%NAME%\n${name}\n\n%VERSION%\n${version}\n\n%FILENAME%\n${file}\n\n%SHA256SUM%\n${digest('official')}\n\n%PGPSIG%\nc2ln\n${dependencies ? `\n%DEPENDS%\n${dependencies}\n\n%OPTDEPENDS%\noptional\n` : ''}`);
    }
    if (command === 'gpg') {
      assert.ok(args.includes('--no-auto-key-retrieve') && args.includes('--verify'));
      assert.equal(readFileSync(args.at(-2), 'utf8'), 'sig');
      return success(`[GNUPG:] VALIDSIG fingerprint\n[GNUPG:] TRUST_${changes.trust ?? 'FULLY'} 0 pgp\n`);
    }
    assert.equal(command, 'pactrans');
    assert.ok(args.includes('--print-only') && args.includes('--resolve-conflicts=none'));
    assert.ok(args.includes(`--dbpath=${database}`));
    const config = readFileSync(args.find(arg => arg.startsWith('--config=')).slice(9), 'utf8');
    assert.match(config, /GPGDir = .*mirroros-hyprlock-[^/]+\/gnupg/);
    const paths = args.includes('--file') ? args.slice(args.indexOf('--file') + 1) : [];
    const localPath = paths.find(path => basename(path) === localFile);
    if (args.includes('--sysupgrade')) {
      if (!localPath) return changes.missingTool ? { status: null, error: { code: 'ENOENT' } }
        : { status: 1, stdout: progress, stderr: changes.blocker ?? blocker };
      const target = changes.target ?? 'installing extra/hyprgraphics (0.7.0-1 -> 0.8.0-1)';
      return success(`${progress}${target}\ninstalling ${localPath} (${locker}) (0.9.7-2.2 -> 0.9.7-2.3)${summary}`);
    }
    const archPath = paths.find(path => basename(path) === officialFile);
    assert.equal(readFileSync(`${archPath}.sig`, 'utf8'), 'sig');
    return success(`${progress}installing ${archPath} (hyprgraphics) (0.7.0-1 -> ${changes.version ?? '0.8.0-1'})\ninstalling ${localPath} (${locker}) (0.9.7-2.2 -> 0.9.7-2.3)${summary}`);
  }
  return { input: { directory, candidate, recipe, database, updates, run }, calls, manifest, officialFile, localFile };
}

test('matches the complete P7-style upgrade with and without official sync targets', t => {
  const { input, calls, manifest } = fixture(t);
  const report = inspectHyprlockSet(input);
  assert.equal(report.state, 'resolved', report.detail);
  assert.equal(report.candidate, input.candidate);
  assert.equal(report.manifest_sha256, digest(JSON.stringify(manifest)));
  assert.deepEqual(report.packages.map(({ name, version }) => [name, version]), [[locker, '0.9.7-2.3'], ['hyprgraphics', '0.8.0-1']]);
  assert.equal(calls.filter(([command]) => command === 'pactrans').length, 3);
  assert.equal(calls.some(([, args]) => args.includes('--dbsync') || args.includes('-y')), false);
});

test('blocks missing or modified archives and a candidate or recipe mismatch', t => {
  const { input, manifest, officialFile, localFile } = fixture(t);
  assert.match(inspectHyprlockSet({ ...input, candidate: 'd'.repeat(40) }).detail, /manifest does not bind/);
  assert.match(inspectHyprlockSet({ ...input, recipe: { ...input.recipe, identity: 'e'.repeat(64) } }).detail, /manifest does not bind/);
  writeFileSync(join(input.directory, localFile), 'tampered');
  assert.match(inspectHyprlockSet(input).detail, /SHA-256 mismatch/);
  writeFileSync(join(input.directory, manifest.hyprlock.file), 'local');
  writeFileSync(join(input.directory, officialFile), 'tampered official');
  assert.match(inspectHyprlockSet(input).detail, /SHA-256 mismatch/);
  rmSync(join(input.directory, officialFile));
  assert.equal(existsSync(join(input.directory, officialFile)), false);
  assert.equal(inspectHyprlockSet(input).state, 'blocked');
});

test('blocks a different official-only failure and any deviation in the archive transaction', t => {
  const different = fixture(t, { blocker: `${blocker}\nerror: another unresolved dependency` });
  assert.match(inspectHyprlockSet(different.input).detail, /did not prove the isolated Hyprlock ABI blocker/);
  const changed = fixture(t, { version: '0.8.1-1' });
  assert.match(inspectHyprlockSet(changed.input).detail, /different transaction/);
});

test('blocks untrusted official signatures and an unavailable resolver', t => {
  const untrusted = fixture(t, { trust: 'UNDEFINED' });
  assert.match(inspectHyprlockSet(untrusted.input).detail, /No trusted Arch signature/);
  const missing = fixture(t, { missingTool: true });
  assert.match(inspectHyprlockSet(missing.input).detail, /requires pacutils/);
});

test('reports new official dependencies along the required chain without approving or staging their archives', t => {
  const target = 'installing extra/hyprgraphics (0.7.0-1 -> 0.8.0-1)\ninstalling extra/librist (0.2.20-1)\ninstalling core/cjson (1.7.19-1)';
  const linked = fixture(t, { target, dependencies: 'librist=0.2.20-1' });
  const result = inspectHyprlockSet(linked.input);
  assert.equal(result.state, 'additions-blocked', result.detail);
  assert.deepEqual(result.additions, [
    { name: 'librist', repo: 'extra', version: '0.2.20-1', file: 'librist-0.2.20-1-x86_64.pkg.tar.zst',
      sha256: digest('official'), required_by: ['hyprgraphics'] },
    { name: 'cjson', repo: 'core', version: '1.7.19-1', file: 'cjson-1.7.19-1-x86_64.pkg.tar.zst',
      sha256: digest('official'), required_by: ['librist'] },
  ]);
  assert.equal(result.packages, undefined);
  assert.equal(linked.calls.some(([command]) => command === 'gpg'), false);
  const unlinked = fixture(t, { target, dependencies: 'unrelated' });
  assert.match(inspectHyprlockSet(unlinked.input).detail, /without a provable required dependency chain/);
  const installed = fixture(t, { target, dependencies: 'librist', installed: 'cjson 1.7.19-1\n' });
  assert.match(inspectHyprlockSet(installed.input).detail, /installed inventory/);
});

test('automatic preparation acquires and verifies every official archive and publishes the exact sync view', t => {
  const target = 'installing extra/hyprgraphics (0.7.0-1 -> 0.8.0-1)\ninstalling extra/librist (0.2.20-1)\ninstalling core/cjson (1.7.19-1)';
  const { input, calls, localFile } = fixture(t, { target, dependencies: 'librist' });
  const root = join(input.directory, 'prepared');
  const acquire = ({ target: archive }) => writeFileSync(archive, 'official');
  const result = inspectHyprlockSet({ ...input, prepare: { root, acquire } });
  assert.equal(result.state, 'prepared-additions', result.detail);
  assert.equal(calls.filter(([command]) => command === 'gpg').length, 3);
  assert.equal(result.action.explicit_sha256, digest('hyprlock-mirroros\n'));
  assert.equal(result.action.inventory_sha256, digest('hyprgraphics 0.7.0-1\nhyprlock-mirroros 0.9.7-2.2\n'));
  assert.deepEqual(result.action.packages.filter(row => row.installed === null).map(row => row.name), ['librist', 'cjson']);
  assert.ok(existsSync(join(result.action.directory, localFile)));
  assert.deepEqual(readdirSync(join(result.action.directory, 'sync')), ['core.db', 'extra.db']);
  assert.equal(readdirSync(result.action.directory).some(name => name.endsWith('.sig')), false);
  const changed = inspectHyprlockSet({ ...input, prepare: { root, acquire: ({ target: archive }) => {
    writeFileSync(archive, 'official');
    writeFileSync(join(input.database, 'sync', 'core.db'), 'drifted');
  } } });
  assert.match(changed.detail, /database changed/);
  assert.deepEqual(readdirSync(root), [basename(result.action.directory)]);
  const bad = fixture(t, { target, dependencies: 'librist', trust: 'UNDEFINED' });
  const badRoot = join(bad.input.directory, 'prepared');
  assert.match(inspectHyprlockSet({ ...bad.input, prepare: { root: badRoot, acquire } }).detail, /No trusted Arch signature/);
  assert.deepEqual(readdirSync(badRoot), []);
});

test('reviewed locker reuse publishes only the B-bound local archive and refuses replacement', t => {
  const { input, localFile, manifest } = fixture(t);
  const root = join(input.directory, 'locker-cache');
  const run = (command, args) => {
    assert.equal(command, 'bsdtar');
    assert.equal(args.at(-1), '.PKGINFO');
    return success(`pkgname = ${locker}\npkgver = ${input.recipe.version}\n`);
  };
  const request = { source: input.directory, root, candidate: input.candidate, recipe: input.recipe, run };
  const directory = reuseHyprlockLocker(request);
  assert.deepEqual(readdirSync(directory).sort(), [localFile, 'hyprlock-set.json'].sort());
  assert.equal(reuseHyprlockLocker(request), directory);
  assert.throws(() => reuseHyprlockLocker({ ...request, candidate: 'd'.repeat(40) }), /does not bind/);
  assert.throws(() => reuseHyprlockLocker({ ...request, run: () => success('pkgname = unwanted\npkgver = 1\n') }), /unexpected package metadata/);
  writeFileSync(join(input.directory, localFile), 'different');
  manifest.hyprlock.sha256 = digest('different');
  writeFileSync(join(input.directory, 'hyprlock-set.json'), JSON.stringify(manifest));
  assert.throws(() => reuseHyprlockLocker(request), /already published/);
  assert.equal(readFileSync(join(directory, localFile), 'utf8'), 'local');
});

test('reviewed locker reuse rebinds unchanged recipes without changing the source or archive bytes', t => {
  const { input, localFile, manifest } = fixture(t);
  const candidate = 'd'.repeat(40);
  const root = join(input.directory, 'locker-cache');
  const run = () => success(`pkgname = ${locker}\npkgver = ${input.recipe.version}\n`);
  const request = { source: input.directory, root, candidate, recipe: input.recipe, from: input.candidate,
    sourceRecipe: input.recipe, run };
  assert.throws(() => reuseHyprlockLocker({ ...request, sourceRecipe: { ...input.recipe, identity: 'e'.repeat(64) } }), /same reviewed Hyprlock recipe/);
  assert.throws(() => reuseHyprlockLocker({ ...request, sourceRecipe: { ...input.recipe, version: '0.9.7-2.4' } }), /same reviewed Hyprlock recipe/);
  assert.throws(() => reuseHyprlockLocker({ ...request, from: 'f'.repeat(40) }), /does not bind/);
  const directory = reuseHyprlockLocker(request);
  assert.deepEqual(JSON.parse(readFileSync(join(directory, 'hyprlock-set.json'))), { ...manifest, candidate });
  assert.deepEqual(JSON.parse(readFileSync(join(input.directory, 'hyprlock-set.json'))), manifest);
  assert.deepEqual(readFileSync(join(directory, localFile)), readFileSync(join(input.directory, localFile)));
});

test('official acquisition uses only configured HTTPS mirrors and rejects a different archive hash', t => {
  const { input } = fixture(t);
  const target = join(input.directory, 'downloaded');
  const attempts = [];
  const run = (command, args) => {
    if (command === 'pacman-conf' && args[0] === 'CacheDir') return success('');
    if (command === 'pacman-conf') return success('http://insecure.invalid/extra/os/x86_64\nhttps://wrong.invalid/extra/os/x86_64\nhttps://right.invalid/extra/os/x86_64\n');
    assert.equal(command, 'curl');
    assert.ok(args.includes('--proto-redir') && args.includes('=https'));
    attempts.push(new URL(args.at(-1)).hostname);
    writeFileSync(args[args.indexOf('--output') + 1], args.at(-1).includes('right.invalid') ? 'verified' : 'different');
    return success();
  };
  acquireOfficialArchive({ run, repo: 'extra', file: 'example-1.pkg.tar.zst', sha256: digest('verified'), target });
  assert.deepEqual(attempts, ['wrong.invalid', 'right.invalid']);
  assert.equal(readFileSync(target, 'utf8'), 'verified');
  assert.equal(existsSync(`${target}.partial`), false);
});

test('fails closed for removals, unexpected targets, unsupported repositories, and unknown output', t => {
  const removed = fixture(t, { target: 'removing local/starship (1.0-1)' });
  assert.match(inspectHyprlockSet(removed.input).detail, /Removal is not permitted/);
  const added = fixture(t, { target: 'installing extra/new-dependency (1.0-1)' });
  assert.match(inspectHyprlockSet(added.input).detail, /does not match the full reviewed Arch upgrade/);
  assert.throws(() => resolvedTargets('installing custom/extra (1.0-1 -> 2.0-1)'), /Invalid or duplicate/);
  assert.throws(() => resolvedTargets('transaction format changed'), /Unrecognized pactrans output/);
});

test('declares the tested upstream resolver from official Arch extra', () => {
  const packages = readFileSync(new URL('../../../capabilities/system/maintenance/packages', import.meta.url), 'utf8');
  assert.match(packages, /^pacutils extra$/m);
});
