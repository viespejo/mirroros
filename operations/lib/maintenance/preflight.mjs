import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { execute, MaintenanceError } from './revision.mjs';

const lines = text => text.trim().split('\n').filter(Boolean);
const packageRows = text => lines(text).map(row => {
  const [name, version] = row.split(/\s+/);
  return { name, version };
});

export function readPackages(run = execute) {
  function query(args, allowEmpty = false) {
    const result = run('pacman', args);
    if (result.status !== 0 && !(allowEmpty && result.status === 1 && !result.stdout && !result.stderr)) {
      throw new MaintenanceError(`Could not read package inventory: pacman ${args.join(' ')}`, 5);
    }
    return packageRows(result.stdout);
  }
  return { installed: query(['-Q']), foreign: query(['-Qm'], true) };
}

function resolvedAdditions(stdout, updates, installed) {
  const targets = new Map();
  for (const row of lines(stdout)) {
    const match = /^(\S+) ([a-z0-9@._+-]+) ([A-Za-z0-9._+:-]+)(?: (.*))?$/.exec(row);
    if (!match || targets.has(match[2])) return null;
    const [, repo, name, candidate, dependencies = ''] = match;
    targets.set(name, { repo, name, candidate, dependencies: dependencies.split(/\s+/).map(dep => dep.split(/[<=>]/, 1)[0]) });
  }
  if (updates.some(({ name, candidate }) => targets.get(name)?.candidate !== candidate)) return null;
  const reached = new Set(updates.map(({ name }) => name));
  const additions = [];
  while (reached.size < targets.size) {
    const previous = reached.size;
    for (const { repo, name, candidate } of targets.values()) {
      if (reached.has(name)) continue;
      if (installed.has(name) || !['core', 'extra', 'multilib'].includes(repo)) return null;
      const required_by = [...reached].filter(parent => targets.get(parent).dependencies.includes(name)).sort();
      if (!required_by.length) continue;
      additions.push({ repo, name, candidate, required_by });
      reached.add(name);
    }
    if (reached.size === previous) return null;
  }
  return additions.sort((a, b) => a.name.localeCompare(b.name));
}

// checkupdates omits packages held by pacman.conf, so read them from the databases it refreshed.
function heldUpdates(run, database) {
  const result = run('pacman', ['-Qu', '--dbpath', database, '--logfile', '/dev/null']);
  // Pacman exits with 1 when there is nothing to upgrade.
  if (result.status === 1) return [];
  if (result.status !== 0) throw new MaintenanceError('Could not read the held Arch updates.', 5);
  return lines(result.stdout).filter(row => row.endsWith(' [ignored]')).map(row => {
    const match = /^(\S+) (\S+) -> (\S+) \[ignored\]$/.exec(row);
    if (!match) throw new MaintenanceError('Unexpected pacman output for held updates.', 6);
    return { name: match[1], installed: match[2], candidate: match[3] };
  });
}

export function archPreflight(run = execute, reviewTransaction) {
  const temporary = mkdtempSync(join(tmpdir(), 'mirroros-checkupdates-'));
  const database = join(temporary, 'db');
  try {
    const result = run('checkupdates', [], { env: { ...process.env, LC_ALL: 'C', CHECKUPDATES_DB: database } });
    if (result.error?.code === 'ENOENT') return { available: false, updates: [], blockers: [] };
    if (![0, 2].includes(result.status)) throw new MaintenanceError('checkupdates could not check the temporary Arch databases.', 5);
    const updates = result.status === 2 ? [] : lines(result.stdout).map(row => {
      const match = /^(\S+) (\S+) -> (\S+)$/.exec(row);
      if (!match) throw new MaintenanceError('Unexpected checkupdates output.', 6);
      return { name: match[1], installed: match[2], candidate: match[3] };
    });
    const held = heldUpdates(run, database);
    const integrity = run('pacman', ['-Dk']);
    if (![0, 1].includes(integrity.status)) throw new MaintenanceError('Could not check installed dependency consistency.', 5);
    const blockers = integrity.status === 0 ? [] : [{
      id: 'installed-package-consistency', detail: (integrity.stderr || integrity.stdout).trim(),
    }];
    let additions = [];
    if (updates.length && !blockers.length) {
      const resolution = run('pacman', ['-Sup', '--dbpath', database, '--logfile', '/dev/null',
        '--noconfirm', '--print-format', '%r %n %v %D']);
      if (resolution.status !== 0) {
        const detail = [resolution.stderr, resolution.stdout].map(text => text?.trim()).filter(Boolean).join('\n');
        blockers.push({ id: 'arch-transaction-resolution',
          detail: detail || 'Pacman could not resolve the proposed full upgrade against the temporary databases.' });
      } else {
        const local = run('pacman', ['-Qq', '--dbpath', database, '--logfile', '/dev/null']);
        if (local.status !== 0) throw new MaintenanceError('Could not read the installed package names.', 5);
        additions = resolvedAdditions(resolution.stdout, updates, new Set(lines(local.stdout)));
        if (!additions) blockers.push({ id: 'arch-transaction-targets',
          detail: 'The resolved targets differ from the upgrades or include an addition without a proven official dependency chain.' });
      }
    }
    const report = { available: true, updates, ...(held.length ? { held } : {}),
      ...(additions?.length ? { additions } : {}), blockers };
    if (reviewTransaction && blockers.length === 1 && blockers[0].id === 'arch-transaction-resolution') {
      report.hyprlock_review = reviewTransaction({ database, updates, run, diagnostic: blockers[0].detail });
    }
    return report;
  } finally {
    rmSync(temporary, { recursive: true, force: true });
  }
}

export async function archNews(fetchFeed = fetch) {
  const url = 'https://archlinux.org/feeds/news/';
  try {
    const response = await fetchFeed(url, { signal: AbortSignal.timeout(15_000) });
    if (!response.ok) throw new Error('HTTP error');
    const feed = await response.text();
    if (!/<rss[\s>]/i.test(feed)) throw new Error('Unexpected feed format');
    const items = [...feed.matchAll(/<item>([\s\S]*?)<\/item>/g)].slice(0, 10).map(([, item]) => {
      const get = name => item.match(new RegExp(`<${name}>([\\s\\S]*?)</${name}>`))?.[1]?.trim();
      return { title: get('title'), url: get('link'), published: get('pubDate') };
    });
    return { url, available: true, items };
  } catch {
    return { url, available: false, items: [] };
  }
}
