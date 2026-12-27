import { spawnSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { lstatSync, mkdirSync, readFileSync, readdirSync, readlinkSync, realpathSync, writeFileSync } from 'node:fs';
import { isAbsolute, join, posix, resolve } from 'node:path';

export const commitPattern = /^[0-9a-f]{40}$/;
export const deliveryPaths = ['operations', 'capabilities', 'image/builder', 'targets'];
export const digest = data => createHash('sha256').update(data).digest('hex');

export class MaintenanceError extends Error {
  constructor(message, status = 2) {
    super(message);
    this.status = status;
  }
}

export function execute(command, args, options = {}) {
  const result = spawnSync(command, args, {
    encoding: 'utf8', maxBuffer: 128 * 1024 * 1024, timeout: 180_000,
    env: { ...process.env, LC_ALL: 'C' }, ...options,
  });
  if (result.error && result.error.code !== 'ENOENT') {
    throw new MaintenanceError(`${command}: ${result.error.message}`, 5);
  }
  return result;
}

export function repository(checkout) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_')));
  const git = (...args) => {
    const raw = args.at(-1)?.raw === true;
    if (raw) args.pop();
    return execute('git', ['--no-replace-objects', '--no-optional-locks', '-C', checkout, ...args], {
      encoding: raw || args[0] === 'archive' ? 'buffer' : 'utf8',
      env: { ...env, LC_ALL: 'C', GIT_NO_LAZY_FETCH: '1' },
    });
  };
  const read = (...args) => {
    const result = git(...args);
    if (result.status !== 0) throw new MaintenanceError(`Cannot read checkout with git ${args[0]}.`);
    return result.stdout;
  };
  const has = (commit, path) => git('cat-file', '-e', path ? `${commit}:${path}` : `${commit}^{commit}`).status === 0;
  return { git, read, has, checkout: resolve(checkout) };
}

export function validateCandidate(repo, candidate, clean) {
  if (!commitPattern.test(candidate) || repo.read('rev-parse', '--verify', `${candidate}^{commit}`).trim() !== candidate) {
    throw new MaintenanceError('Candidate must be an explicit full commit ID.');
  }
  if (clean && repo.read('status', '--porcelain=v1', '--untracked-files=all', '--ignore-submodules=none').length) {
    throw new MaintenanceError('Planning requires a clean checkout.');
  }
}

export function revisionRange(repo, active, candidate) {
  if (!active.exact || !repo.has(active.commit)) return { complete: false, commits: [], changed: [] };
  const readList = (...args) => repo.read(...args).trimEnd().split('\n').filter(Boolean);
  const ancestor = repo.git('merge-base', '--is-ancestor', active.commit, candidate).status === 0;
  const shallow = repo.read('rev-parse', '--is-shallow-repository').trim() === 'true';
  const commits = readList('rev-list', '--topo-order', '--reverse', `${active.commit}..${candidate}`);
  const changed = repo.read('diff', '--name-only', '--no-renames', '-z', active.commit, candidate, '--').split('\0').filter(Boolean);
  return { complete: ancestor && !shallow, commits, changed };
}

function entries(root, directory = '') {
  return readdirSync(join(root, directory)).sort().flatMap(name => {
    const path = posix.join(directory, name);
    const full = join(root, path);
    const stat = lstatSync(full);
    if (stat.isDirectory()) return [{ path, type: 'directory' }, ...entries(root, path)];
    if (stat.isFile()) {
      return [{ path, type: 'file', executable: Boolean(stat.mode & 0o111), sha256: digest(readFileSync(full)) }];
    }
    if (stat.isSymbolicLink()) {
      const target = readlinkSync(full);
      const resolved = posix.normalize(posix.join(directory, target));
      if (!isAbsolute(target) && resolved !== '..' && !resolved.startsWith('../') &&
          realpathSync(full).startsWith(`${realpathSync(root)}/`)) return [{ path, type: 'symlink', target }];
    }
    throw new MaintenanceError(`Unsupported or escaping archive entry: ${path}`);
  });
}

export function stageCandidate(repo, commit, runDirectory) {
  const root = join(runDirectory, 'candidate');
  mkdirSync(root, { mode: 0o700 });
  const archive = repo.git('archive', '--format=tar', commit, '--', ...deliveryPaths);
  if (archive.status !== 0) throw new MaintenanceError('Could not archive the candidate delivery tree.');
  const extraction = execute('tar', ['-xf', '-', '--no-same-owner', '--no-same-permissions', '-C', root], {
    input: archive.stdout, env: { ...process.env, TAR_OPTIONS: '', LC_ALL: 'C' },
  });
  if (extraction.status !== 0) throw new MaintenanceError('Could not extract the candidate delivery tree.', 5);
  const listed = entries(root);
  const tree = new Map(repo.read('ls-tree', '-r', '-t', '-z', commit, '--', ...deliveryPaths).split('\0').filter(Boolean)
    .map(row => { const tab = row.indexOf('\t'); return [row.slice(tab + 1), row.slice(0, tab)]; }));
  // ls-tree omits the parent of an explicitly selected subtree.
  for (const path of deliveryPaths) {
    const parent = posix.dirname(path);
    if (parent !== '.') tree.set(parent, 'parent');
  }
  for (const entry of listed) {
    const expected = tree.get(entry.path);
    const [mode, type, hash] = expected?.split(' ') ?? [];
    if (entry.type === 'directory') {
      if (type !== 'tree' && expected !== 'parent') throw new MaintenanceError(`Unexpected archive directory: ${entry.path}`);
    } else {
      const actualMode = entry.type === 'symlink' ? '120000' : entry.executable ? '100755' : '100644';
      const data = entry.type === 'symlink' ? Buffer.from(entry.target) : readFileSync(join(root, entry.path));
      const actualHash = createHash('sha1').update(`blob ${data.length}\0`).update(data).digest('hex');
      if (type !== 'blob' || mode !== actualMode || hash !== actualHash) {
        throw new MaintenanceError(`Archive differs from the committed tree: ${entry.path}`);
      }
    }
    tree.delete(entry.path);
  }
  if (tree.size) throw new MaintenanceError('The archive omits entries from the candidate delivery tree.');
  const inventory = { schema_version: 1, commit, paths: deliveryPaths, entries: listed };
  const content = `${JSON.stringify(inventory, null, 2)}\n`;
  for (const [file, type, object] of [['commit.object', 'commit', commit], ['root.tree', 'tree', `${commit}^{tree}`],
    ['image.tree', 'tree', `${commit}:image`]]) {
    const result = repo.git('cat-file', type, object, { raw: true });
    if (result.status !== 0) throw new MaintenanceError(`Could not read the candidate ${file}.`);
    writeFileSync(join(runDirectory, file), result.stdout, { mode: 0o600, flag: 'wx' });
  }
  writeFileSync(join(runDirectory, 'manifest.json'), content, { mode: 0o600, flag: 'wx' });
  return { directory: root, manifest: join(runDirectory, 'manifest.json'), sha256: digest(content) };
}

export function createRun(cache) {
  const id = randomUUID();
  mkdirSync(cache, { recursive: true, mode: 0o700 });
  const directory = join(cache, id);
  mkdirSync(directory, { mode: 0o700 });
  return { id, directory };
}
