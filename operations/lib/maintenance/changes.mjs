import { lstatSync, readFileSync, realpathSync } from 'node:fs';
import { join, posix } from 'node:path';
import { digest } from './revision.mjs';
import { packageScope } from './registry.mjs';

function trackedFiles(repo, commit) {
  const result = repo.git('grep', '-z', '-E', '^[[:space:]]*cfg_tracked_file ', commit, '--', 'capabilities');
  if (result.status !== 0) return { files: new Map(), uncertain: result.status !== 1 };
  const files = new Map();
  let uncertain = false;
  for (const row of result.stdout.split('\n').filter(Boolean)) {
    const nul = row.indexOf('\0');
    const script = row.slice(commit.length + 1, nul);
    const match = /^\s*cfg_tracked_file\s+"\$STEP_DIR\/([A-Za-z0-9._+/\-]+)"\s+(["']?)(\/(?:[A-Za-z0-9._+-]+\/)*[A-Za-z0-9._+-]+)\2\s+[0-7]{3,4}(?:\s|$)/.exec(row.slice(nul + 1));
    if (!match || !script.endsWith('/apply') || posix.normalize(match[3]) !== match[3] ||
        match[1].split('/').some(part => part === '..' || part === '.')) {
      uncertain = true;
      continue;
    }
    files.set(match[3], files.has(match[3]) ? null : posix.join(posix.dirname(script), match[1]));
  }
  return { files, uncertain };
}

export function reviewRetirements(repo, a, b, root = '/') {
  const old = trackedFiles(repo, a);
  const next = trackedFiles(repo, b);
  const files = [...old.files.keys()].filter(path => !next.files.has(path)).sort().map(path => {
    const installed = join(root, path);
    const record = join(root, `/var/lib/mirroros/configure/delivered${path}.sha256`);
    const source = old.files.get(path);
    const blob = source ? repo.git('show', `${a}:${source}`) : null;
    let matchesRecord = false;
    let sha256 = null;
    try {
      if ([installed, record].every(file => lstatSync(file).isFile() && realpathSync(file) === file)) {
        sha256 = digest(readFileSync(installed));
        matchesRecord = sha256 === readFileSync(record, 'utf8').trim();
      }
    } catch (error) {
      if (!['ENOENT', 'EACCES'].includes(error.code)) throw error;
    }
    const exact = matchesRecord && blob?.status === 0 && digest(blob.stdout) === sha256;
    return { path, matchesRecord, disposition: exact && !next.uncertain ? 'propose-retirement' : 'preserve',
      reason: exact && !next.uncertain ? 'Unmodified delivery from A.' : 'Modified file or incomplete delivery evidence.' };
  });
  function packages(commit) {
    const paths = repo.read('ls-tree', '-r', '--name-only', '-z', commit, '--', 'capabilities').split('\0');
    const names = paths.filter(path => path.endsWith('/packages')).flatMap(path =>
      repo.read('show', `${commit}:${path}`).split('\n').map(line => line.trim().split(/\s+/)[0]));
    return new Set(names.filter(name => /^[a-z0-9@._+-]+$/.test(name)));
  }
  const candidate = packages(b);
  return { files, packages: [...packages(a)].filter(name => !candidate.has(name)).sort(),
    complete: !old.uncertain && !next.uncertain };
}

export function classifyPackages(inventory, previous, next, { bootLayout } = {}) {
  const managed = new Set([...previous, ...next].map(entry => entry.name));
  const before = new Map(previous.map(entry => [entry.name, entry]));
  const installed = new Map(inventory.installed.map(entry => [entry.name, entry.version]));
  return {
    arch: inventory.installed.filter(entry => !inventory.foreign.some(foreign => foreign.name === entry.name)),
    user_managed: inventory.foreign.filter(entry => !managed.has(entry.name)),
    retired: previous.filter(entry => !next.some(candidate => candidate.name === entry.name)).map(entry => entry.name),
    mirroros_managed: next.map(entry => {
      const scope = packageScope(entry);
      const applicable = scope === 'configured' ? true : scope === 'installed' ? installed.has(entry.name)
        : scope === 'boot-limine' && bootLayout === 'limine' ? true
          : scope === 'boot-limine' && bootLayout === 'systemd-boot' ? false : null;
      return { ...entry, scope, applicable, installed: installed.get(entry.name) ?? null,
        changed: before.get(entry.name)?.identity !== entry.identity,
        drifted: applicable === true && (!installed.has(entry.name) || Boolean(entry.version && entry.version !== installed.get(entry.name))),
      };
    }),
  };
}

export function makeDecisions(input) {
  const { active, candidate, range, arch, news, packages, retirements, chrome, bootLayout, approvals = [] } = input;
  if (!arch.available) return {
    mode: 'preparation', actions: [{ kind: 'prepare-pacman-contrib' }], blockers: [], risks: [],
    migrations: [], restart: 'none', ready: true,
  };
  const blockers = [...arch.blockers];
  const risks = [];
  const risk = (id, detail) => risks.push({ id, detail, accepted: approvals.includes(id) });
  if (!active.exact) risk('inexact-active', 'The installed revision is inexact; its full range cannot be verified.');
  else if (!range.complete) risk('incomplete-range', 'History is missing, shallow, or divergent. Review the revision jump.');
  if (!news.available) risk('arch-news-unavailable', 'Check Arch news manually before applying.');
  else if (arch.updates.length && news.items.length) risk('arch-news-review', 'Review Arch news for required manual intervention.');
  if (!retirements.complete) risk('retirement-review', 'Some deliveries cannot be compared automatically; preserve ambiguous files.');
  if (arch.updates.length && [...packages.user_managed, ...packages.mirroros_managed].some(entry => entry.version || entry.installed)) {
    risk('external-compatibility', 'An Arch upgrade may affect dependencies, libraries, language runtimes or ABI compatibility of external packages.');
  }
  const migrations = active.legacy ? [{ kind: 'migrate-legacy-configure', required: true }] : [];
  if (migrations.length) risk('legacy-migration', 'Approve preserving the original configure payload as revision A.');
  const updated = new Set(arch.updates.map(({ name }) => name));
  const triggers = entry => (entry.rebuild_with ?? []).filter(name => updated.has(name));
  const local = packages.mirroros_managed.filter(entry => entry.action === 'configure' && entry.applicable === true &&
    (entry.changed || entry.drifted || triggers(entry).length));
  for (const entry of local.filter(entry => !entry.changed)) {
    if (entry.drifted) risk(`recipe-drift-${entry.name}`, `Repair missing or incompatible installed version of ${entry.name} using the unchanged approved recipe.`);
    else risk(`recipe-rebuild-${entry.name}`, `Rebuild ${entry.name} from the unchanged approved recipe because this upgrade updates ${triggers(entry).join(', ')}.`);
  }
  if (chrome?.state === 'unavailable') risk('chrome-channel-unavailable', 'Chrome was not checked; no Chrome update is authorized.');
  if (chrome?.state === 'invalid') blockers.push({ id: 'chrome-channel-integrity', detail: 'The signed Chrome release could not be verified.' });
  const limineManaged = packages.mirroros_managed.filter(entry => entry.action === 'limine' && entry.applicable === true);
  if (packages.mirroros_managed.some(entry => entry.scope === 'boot-limine') && !['limine', 'systemd-boot'].includes(bootLayout)) {
    blockers.push({ id: 'boot-layout-unconfirmed', detail: 'Determine the installed boot layout before planning maintenance; Limine applicability could not be established.' });
  }
  const limine = limineManaged.filter(entry => entry.changed || entry.drifted);
  const actions = [...migrations.map(({ kind }) => ({ kind })), arch.additions?.length
    ? { kind: 'arch-upgrade-additions', updates: arch.updates, additions: arch.additions }
    : { kind: 'arch-upgrade', updates: arch.updates }];
  if (chrome?.state === 'update') {
    actions.push({ kind: 'chrome-update', installed: chrome.installed, version: chrome.version, sha256: chrome.sha256 });
  }
  if (limine.length) actions.push({ kind: 'limine-update',
    packages: limineManaged.map(entry => entry.name) });
  actions.push({ kind: 'configure', revision: candidate, packages: local.map(entry => entry.name) },
    { kind: 'activate', revision: candidate }, { kind: 'verify' });
  let restart = 'none';
  const archTargets = [...arch.updates, ...(arch.additions ?? [])];
  if (limine.length || archTargets.some(({ name }) => /^(?:linux(?:-lts|-zen|-hardened)?(?:-headers)?|mkinitcpio|limine|.*-dkms)$/.test(name))) {
    restart = 'reboot-required';
  } else if (archTargets.some(({ name }) => /^(?:glibc|systemd|linux-firmware)/.test(name))) {
    restart = 'reboot-recommended';
  } else if (range.changed.some(path => path.startsWith('capabilities/desktop/compositor/'))) {
    restart = 'graphical-session-review';
  } else if (range.changed.some(path => /\.(?:service|timer)$/.test(path))) {
    restart = 'service-restart-review';
  }
  return { mode: 'maintenance', actions, blockers, risks, migrations, restart,
    ready: blockers.length === 0 && risks.every(entry => entry.accepted) };
}
