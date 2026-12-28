import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { commitPattern, digest, execute, MaintenanceError, repository } from './revision.mjs';

const sender = '/usr/share/mirroros/shell/notifications/mirroros-notification-send';
const review = 'Use the mirroros-maintenance skill or run maintenance inspect.';
const newsWindow = 30 * 24 * 60 * 60 * 1000;

export function noticeCandidates(report, newer, now = Date.now()) {
  const notices = [];
  const add = (kind, identity, title, critical = false) => {
    notices.push({ kind, key: digest(JSON.stringify(identity)), title, critical });
  };
  const { state, arch, news } = report;
  if (state?.phase === 'failed') {
    const mutating = ['prepare-pacman-contrib', 'migrate-legacy-configure', 'arch-upgrade', 'chrome-update',
      'configure', 'activate'];
    const critical = state.status === 6 || (state.completed ?? []).some(step => mutating.includes(step)) ||
      (state.status === 5 && mutating.includes(state.step));
    add('failure', [state.run_id, state.status, state.step, state.completed], 'MirrorOS maintenance stopped', critical);
  } else if (state?.verification === 'pending') {
    add('verification', state.run_id, 'MirrorOS maintenance verification is pending');
  }
  if (arch.blockers.some(blocker => blocker.id === 'installed-package-consistency')) {
    add('integrity', arch.blockers, 'Installed Arch packages have consistency problems', true);
  }
  if (newer.length) add('revision', newer, 'New MirrorOS revisions are available');
  if (arch.updates.length) {
    add('arch', arch.updates.map(({ name, candidate }) => `${name}=${candidate}`).sort(), 'Arch updates are available');
  }
  const recent = news.items.filter(({ url, published }) => {
    const age = now - Date.parse(published);
    return url && age >= 0 && age <= newsWindow;
  }).sort((a, b) => Date.parse(b.published) - Date.parse(a.published) || a.url.localeCompare(b.url));
  if (recent.length) add('news', recent[0].url, 'Recent Arch Linux news may affect maintenance');
  for (const { id, title, issues, kernel } of report.upstream_fixes ?? []) {
    const closed = issues.filter(({ state }) => state === 'closed').map(({ url }) => url);
    // An incomplete read would change the identity and repeat the notice.
    if (closed.length && issues.every(({ state }) => state !== 'unavailable')) {
      add(`upstream-issue-${id}`, closed, `Upstream report closed, review it: ${title}`);
    }
    if (kernel.state === 'included') add(`upstream-kernel-${id}`, id, `Arch kernel with a possible fix: ${title}`);
  }
  return notices;
}

export function sendNotices(notices, cache, run = execute) {
  const path = join(cache, 'notices.json');
  let delivered = {};
  try { delivered = JSON.parse(readFileSync(path, 'utf8')); } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  const sent = [];
  for (const { kind, key, title, critical } of notices) {
    if (delivered[kind] === key) continue;
    mkdirSync(cache, { recursive: true, mode: 0o700 });
    const args = critical ? ['-u', 'critical'] : ['--app-name', 'mirroros-maintenance', '-u', 'normal'];
    if (run(sender, [...args, '--', title, review]).status !== 0) {
      throw new MaintenanceError('Could not send maintenance notice.', 5);
    }
    delivered[kind] = key;
    const temporary = join(cache, `.notices-${randomUUID()}`);
    try {
      writeFileSync(temporary, `${JSON.stringify(delivered)}\n`, { flag: 'wx', mode: 0o600 });
      renameSync(temporary, path);
    } finally { rmSync(temporary, { force: true }); }
    sent.push(kind);
  }
  return sent;
}

export async function inspectAndNotify(input, {
  analyze, archPreflight, readPackages, installedIdentity, cache,
  openRepository = repository, run = execute, now = Date.now(),
}) {
  const problems = [];
  const installation = installedIdentity();
  let arch, inventory, repo;
  try { arch = archPreflight(); } catch { problems.push('Arch preflight failed.'); }
  try { inventory = readPackages(); } catch { problems.push('Installed package inventory is unavailable.'); }
  const checkout = input.checkout ?? process.env.MIRROROS_MAINTENANCE_CHECKOUT;
  if (checkout) {
    try {
      const configured = openRepository(checkout);
      if (configured.git('fetch', '--all', '--no-tags', '--no-recurse-submodules', '--no-auto-maintenance',
        '--no-write-fetch-head').status !== 0) throw new Error('fetch failed');
      repo = configured;
    } catch { problems.push('Could not fetch remote refs in the maintainer checkout.'); }
  }
  const { output } = await analyze({ ...input, checkout: repo ? checkout : undefined }, {
    installation, arch: arch ?? { available: false, updates: [], blockers: [] },
    inventory: inventory ?? { installed: [], foreign: [] },
  });
  if (!output.news.available) problems.push('Arch Linux news is unavailable.');
  if (output.upstream_fixes.some(({ issues, kernel }) => [...issues, kernel].some(({ state }) => state === 'unavailable'))) {
    problems.push('The state of a watched upstream fix is unavailable.');
  }
  const active = installation.active.commit;
  const newer = repo && commitPattern.test(active ?? '') && repo.has(active) ? [...new Set(output.refs
    .map(row => row.split(' ')[0]).filter(commit => commitPattern.test(commit) && commit !== active &&
      repo.git('merge-base', '--is-ancestor', active, commit).status === 0))].sort() : [];
  const sent = sendNotices(noticeCandidates(output, newer, now), cache, run);
  return { output: { ...output, notifications: { newer, sent, problems } }, status: problems.length ? 5 : 0 };
}
