import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import test from 'node:test';
import { inspectHyprlockSet, resolvedTargets } from '../../../operations/lib/maintenance/hyprlock.mjs';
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
  const calls = [];
  function run(command, args) {
    calls.push([command, args]);
    if (command === 'pacman-conf') return success(`[options]\nGPGDir = ${keyring}\n`);
    if (command === 'pacman') return success('hyprgraphics 0.7.0-1\nhyprlock-mirroros 0.9.7-2.2\n');
    if (command === 'bsdtar') {
      assert.deepEqual(args, ['-xOf', join(database, 'sync', 'extra.db'), '--', 'hyprgraphics-0.8.0-1/desc']);
      return success(`%NAME%\nhyprgraphics\n\n%VERSION%\n0.8.0-1\n\n%FILENAME%\n${officialFile}\n\n%SHA256SUM%\n${digest('official')}\n\n%PGPSIG%\nc2ln\n`);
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

test('fails closed for removals, new dependencies, unsupported repositories, and unknown output', t => {
  const removed = fixture(t, { target: 'removing local/starship (1.0-1)' });
  assert.match(inspectHyprlockSet(removed.input).detail, /Removal is not permitted/);
  const added = fixture(t, { target: 'installing extra/new-dependency (1.0-1)' });
  assert.match(inspectHyprlockSet(added.input).detail, /New target or unrecognized/);
  assert.throws(() => resolvedTargets('installing custom/extra (1.0-1 -> 2.0-1)'), /Invalid or duplicate/);
  assert.throws(() => resolvedTargets('transaction format changed'), /unrecognized/);
});

test('declares the tested upstream resolver from official Arch extra', () => {
  const packages = readFileSync(new URL('../../../capabilities/system/maintenance/packages', import.meta.url), 'utf8');
  assert.match(packages, /^pacutils extra$/m);
});
