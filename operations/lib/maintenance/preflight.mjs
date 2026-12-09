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
    const integrity = run('pacman', ['-Dk']);
    if (![0, 1].includes(integrity.status)) throw new MaintenanceError('Could not check installed dependency consistency.', 5);
    const blockers = integrity.status === 0 ? [] : [{
      id: 'installed-package-consistency', detail: (integrity.stderr || integrity.stdout).trim(),
    }];
    if (updates.length && !blockers.length) {
      const resolution = run('pacman', ['-Sup', '--dbpath', database, '--logfile', '/dev/null',
        '--noconfirm', '--print-format', '%n %v']);
      if (resolution.status !== 0) {
        const detail = [resolution.stderr, resolution.stdout].map(text => text?.trim()).filter(Boolean).join('\n');
        blockers.push({ id: 'arch-transaction-resolution',
          detail: detail || 'Pacman could not resolve the proposed full upgrade against the temporary databases.' });
      }
    }
    const report = { available: true, updates, blockers };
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
