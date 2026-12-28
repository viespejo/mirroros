import assert from 'node:assert/strict';
import { mkdtempSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { analyze } from '../../../../operations/lib/maintenance/main.mjs';
import { inspectAndNotify, noticeCandidates, sendNotices } from '../../../../operations/lib/maintenance/notify.mjs';
import { execute } from '../../../../operations/lib/maintenance/revision.mjs';

const now = Date.parse('2026-12-05T00:00:00Z');
const arch = { available: true, updates: [], blockers: [] };
const news = { available: true, items: [] };
const inventory = { installed: [], foreign: [] };
const fallback = { schema_version: 1, packages: [] };

function temporary(t) {
  const root = mkdtempSync(join(tmpdir(), 'mirroros-notify-'));
  t.after(() => rmSync(root, { force: true, recursive: true }));
  return root;
}

function git(...args) {
  const result = execute('git', args);
  assert.equal(result.status, 0, result.stderr);
  return result.stdout.trim();
}

function commit(repo, value) {
  writeFileSync(join(repo, 'revision'), value);
  git('-C', repo, 'add', 'revision');
  git('-C', repo, '-c', 'user.name=MirrorOS Test', '-c', 'user.email=test@example.invalid',
    '-c', 'commit.gpgsign=false', 'commit', '-qm', value);
  return git('-C', repo, 'rev-parse', 'HEAD');
}

function record(calls) {
  return (command, args) => {
    calls.push({ command, args });
    return { status: 0 };
  };
}

test('inspect --notify fetches a newer revision without touching HEAD, the worktree or staging a plan', async t => {
  const root = temporary(t);
  const remote = join(root, 'remote');
  const checkout = join(root, 'checkout');
  const cache = join(root, 'cache');
  git('init', '-qb', 'main', remote);
  const a = commit(remote, 'A');
  git('clone', '-q', remote, checkout);
  const b = commit(remote, 'B');
  writeFileSync(join(checkout, 'revision'), 'user edit');
  const before = git('-C', checkout, 'status', '--porcelain');
  const calls = [];
  const input = { mode: 'inspect', notify: true, checkout };
  const deps = {
    analyze: (request, options) => analyze(request, { ...options, fallback, cache, readNews: async () => news,
      readBootLayout: () => 'systemd-boot', readFixes: async () => [] }),
    installedIdentity: () => ({ active: { commit: a, revision: a, exact: true }, state: null }),
    archPreflight: () => arch, readPackages: () => inventory, cache, now, run: record(calls),
  };
  const first = await inspectAndNotify(input, deps);
  assert.equal(first.status, 0);
  assert.deepEqual(first.output.notifications.newer, [b]);
  assert.deepEqual(first.output.notifications.sent, ['revision']);
  assert.equal(git('-C', checkout, 'rev-parse', 'HEAD'), a);
  assert.equal(git('-C', checkout, 'rev-parse', 'refs/remotes/origin/main'), b);
  assert.equal(git('-C', checkout, 'status', '--porcelain'), before);
  assert.deepEqual(readdirSync(cache), ['notices.json']);
  assert.deepEqual((await inspectAndNotify(input, deps)).output.notifications.sent, []);
  assert.equal(calls.length, 1);
  assert.ok(calls[0].command.endsWith('/mirroros-notification-send'));
  assert.deepEqual(calls[0].args.slice(0, 4), ['--app-name', 'mirroros-maintenance', '-u', 'normal']);
});

test('only critical bad states bypass DND; stale news and Chrome do not send notices', t => {
  const root = temporary(t);
  const report = {
    state: { phase: 'failed', status: 5, run_id: 'one', step: 'configure', completed: ['arch-upgrade'] },
    arch: { ...arch, updates: [{ name: 'linux', candidate: '2' }] },
    news: { ...news, items: [
      { url: 'https://archlinux.org/news/current/', published: '2026-12-04' },
      { url: 'https://archlinux.org/news/stale/', published: '2026-10-04' },
    ] },
    chrome: { state: 'update' },
  };
  const notices = noticeCandidates(report, [], now);
  const calls = [];
  assert.deepEqual(sendNotices(notices, root, record(calls)), ['failure', 'arch', 'news']);
  assert.deepEqual(calls[0].args.slice(0, 3), ['-u', 'critical', '--']);
  assert.ok(calls.slice(1).every(call => call.args[0] === '--app-name'));
  report.news.items.pop();
  assert.deepEqual(sendNotices(noticeCandidates(report, [], now), root, record(calls)), []);
  report.state = { verification: 'pending', run_id: 'two' };
  assert.deepEqual(sendNotices(noticeCandidates(report, [], now), root, record(calls)), ['verification']);
  assert.equal(calls.at(-1).args[0], '--app-name');
  report.state = { phase: 'failed', run_id: 'three', status: 2, step: 'preflight', completed: [] };
  assert.equal(noticeCandidates(report, [], now)[0].critical, false);
});

test('failed delivery stays retryable', t => {
  const root = temporary(t);
  const notices = noticeCandidates({ arch, news, state: { verification: 'pending', run_id: 'one' } }, [], now);
  assert.throws(() => sendNotices(notices, root, () => ({ status: 1 })), { status: 5 });
  assert.deepEqual(readdirSync(root), []);
  assert.deepEqual(sendNotices(notices, root, record([])), ['verification']);
});

test('failed preflight and fetch still allow a recorded state notice', async t => {
  const cache = temporary(t);
  const calls = [];
  const result = await inspectAndNotify({ mode: 'inspect', notify: true, checkout: '/test/checkout' }, {
    analyze: (request, options) => analyze(request, { ...options, fallback, cache, readNews: async () => news,
      readBootLayout: () => 'systemd-boot', readFixes: async () => [] }),
    installedIdentity: () => ({ active: {}, state: { verification: 'pending', run_id: 'one' } }),
    archPreflight: () => { throw new Error('test failure'); }, readPackages: () => inventory,
    openRepository: () => ({ git: () => ({ status: 1 }) }), cache, now, run: record(calls),
  });
  assert.equal(result.status, 5);
  assert.deepEqual(result.output.notifications.newer, []);
  assert.deepEqual(result.output.notifications.sent, ['verification']);
  assert.equal(result.output.notifications.problems.length, 2);
});
