import { readFileSync, readlinkSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { archNews, archPreflight, readPackages } from './preflight.mjs';
import { classifyPackages, makeDecisions, reviewRetirements } from './changes.mjs';
import { buildLimineSet, inspectLimineSet } from './limine.mjs';
import { inspectHyprlockSet } from './hyprlock.mjs';
import { inspectAndNotify } from './notify.mjs';
import { registryPath, resolveRegistry } from './registry.mjs';
import { commitPattern, createRun, digest, execute, MaintenanceError, repository, revisionRange, stageCandidate, validateCandidate } from './revision.mjs';

const base = '/usr/local/lib/mirroros';
const defaultCache = () => join(process.env.XDG_CACHE_HOME || join(homedir(), '.cache'), 'mirroros', 'maintenance');
const installedRegistry = fileURLToPath(new URL(`../../../${registryPath}`, import.meta.url));
const readJson = path => JSON.parse(readFileSync(path, 'utf8'));
function optional(read, path) {
  try { return read(path); } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return null;
  }
}

export function installedIdentity(root = '/') {
  const state = optional(readJson, join(root, '/var/lib/mirroros/maintenance/state.json'));
  const current = optional(readlinkSync, join(root, base, 'current'));
  const match = /^revisions\/([0-9a-f]{40}|(?:installer|legacy)-[a-zA-Z0-9]{10})$/.exec(current ?? '');
  if (current && !match) throw new MaintenanceError('Installed current link does not identify a revision.', 6);
  const payload = join(root, base, current ?? '');
  const identity = optional(readJson, join(payload, 'identity.json'));
  const inferredIso = identity && (!current || match[1].startsWith('installer-') || identity.commit === match[1]) ? identity : null;
  const commit = match && commitPattern.test(match[1]) ? match[1] : identity?.commit ?? null;
  const exact = commitPattern.test(commit ?? '') && (current ? commit === match[1] : identity?.dirty === false);
  return { iso: state?.iso ?? inferredIso, active: { revision: match?.[1] ?? null, commit, exact, legacy: !current }, state };
}

function options(args) {
  const [mode, ...rest] = args;
  if (!['inspect', 'plan', 'build-limine'].includes(mode)) throw new MaintenanceError('Expected inspect, plan, or build-limine.');
  let values;
  try {
    ({ values } = parseArgs({ args: rest, options: {
      checkout: { type: 'string' }, candidate: { type: 'string' }, 'accept-risk': { type: 'string', multiple: true },
      'limine-set': { type: 'string' }, 'hyprlock-set': { type: 'string' }, 'reuse-set': { type: 'string' }, notify: { type: 'boolean' },
    } }));
  } catch (error) { throw new MaintenanceError(error.message); }
  if ((mode !== 'inspect' && (!values.checkout || !values.candidate)) || (values.candidate && !values.checkout)) {
    throw new MaintenanceError('Specify --checkout PATH and an explicit --candidate COMMIT.');
  }
  if (mode !== 'plan' && (values['accept-risk'] || values['limine-set'] !== undefined || values['hyprlock-set'] !== undefined)) {
    throw new MaintenanceError('Risk approvals and explicit package sets are only valid for plan.');
  }
  if (values['reuse-set'] !== undefined && mode !== 'build-limine') {
    throw new MaintenanceError('Use --reuse-set only with build-limine.');
  }
  if (values.notify && (mode !== 'inspect' || values.candidate !== undefined)) {
    throw new MaintenanceError('--notify is only valid for inspect without an explicit candidate.');
  }
  return { mode, ...values };
}

export function readChrome(installed, run = execute) {
  if (!installed) return null;
  const result = run('/usr/share/mirroros/browser/chrome-channel', []);
  if (result.status === 11) return { state: 'invalid' };
  if (result.status !== 0) return { state: 'unavailable' };
  const [release, sha256] = result.stdout.trim().split('\t');
  if (!/^[0-9]+(?:\.[0-9]+){3}-[1-9][0-9]*$/.test(release) || !/^[0-9a-f]{64}$/.test(sha256 ?? '')) {
    return { state: 'invalid' };
  }
  const version = `${release}.1`;
  const comparison = run('vercmp', [version, installed]);
  if (comparison.status !== 0 || !/^(?:-1|0|1)$/.test(comparison.stdout.trim())) return { state: 'unavailable' };
  return { state: comparison.stdout.trim() === '1' ? 'update' : 'current', installed, version, sha256 };
}

export async function analyze(input, {
  installation = installedIdentity(), inventory = readPackages(), arch, readArch = archPreflight, readNews = archNews,
  fallback = readJson(installedRegistry), checkChrome = readChrome, cache = defaultCache(),
} = {}) {
  const planning = input.mode === 'plan';
  const { active, state } = installation;
  const candidate = input.candidate ?? null;
  const repo = input.checkout ? repository(input.checkout) : null;
  if (candidate) validateCandidate(repo, candidate, planning);
  const news = await readNews();
  const refs = repo ? repo.read('for-each-ref', '--count=50', '--format=%(objectname) %(refname:short)', 'refs/remotes')
    .trim().split('\n').filter(Boolean) : [];
  const range = candidate ? revisionRange(repo, active, candidate) : { complete: false, commits: [], changed: [] };
  const existing = fallback.packages.map(({ name, action }) => ({ name, action }));
  const previous = repo && commitPattern.test(active.commit ?? '') && repo.has(active.commit)
    ? resolveRegistry(repo, active.commit, fallback) : existing;
  const next = candidate ? resolveRegistry(repo, candidate, fallback, { required: planning }) : previous;
  const packages = classifyPackages(inventory, previous, next);
  const hyprlockSet = input['hyprlock-set'];
  const review = hyprlockSet === undefined ? undefined : context => inspectHyprlockSet({
    ...context, directory: hyprlockSet, candidate, recipe: next.find(entry => entry.name === 'hyprlock-mirroros'),
  });
  arch ??= readArch(undefined, review);
  const retirements = range.complete ? reviewRetirements(repo, active.commit, candidate) : { files: [], packages: [], complete: false };
  const browser = packages.mirroros_managed.find(entry => entry.name === 'google-chrome' && entry.action === 'chrome');
  const chrome = !input.notify && arch.available && browser?.installed ? checkChrome(browser.installed) : null;
  const decisions = makeDecisions({ active, candidate, range, arch, news, packages, retirements, chrome,
    approvals: input['accept-risk'] ?? [] });
  // Match the privileged writer's gate on the published state. It rechecks under lock.
  if (state?.phase === 'running' || (state?.phase === 'failed' && state.safe_retry !== true && state.status !== 2)) {
    decisions.blockers.unshift({ id: 'maintenance-attempt-unresolved',
      detail: 'The recorded maintenance attempt blocks a new apply. Use maintenance recover and follow the maintenance recovery procedure before starting another run.' });
    decisions.actions = [];
    decisions.ready = false;
  }
  const limineAction = decisions.actions.find(action => action.kind === 'limine-update');
  if (limineAction) {
    const set = await inspectLimineSet(repo, candidate, input['limine-set']);
    if (set.state === 'verified') {
      const { state: _state, ...approved } = set;
      Object.assign(limineAction, approved);
    } else {
      limineAction.package_set = set;
      decisions.blockers.push({ id: 'limine-set-required',
        detail: 'Produce the candidate set with maintenance build-limine (optionally --reuse-set PATH) and replan with --limine-set PATH.' });
      decisions.ready = false;
    }
  }
  if (hyprlockSet !== undefined) {
    const review = arch.hyprlock_review;
    decisions.blockers.push(review?.state === 'resolved' ? { id: 'hyprlock-runner-unsupported',
      detail: 'The transaction was resolved for review only. The installed runner does not support coordinated Hyprlock apply.' }
      : { id: 'hyprlock-review-blocked', detail: review?.detail ?? 'The prerequisite official transaction blocker was not demonstrated.' });
    decisions.actions = [];
    decisions.ready = false;
  }
  const report = { schema_version: 1, ...installation, candidate, refs, range, arch, news, packages, chrome, retirements, ...decisions };
  if (!candidate && arch.available) {
    report.actions = [];
    report.ready = false;
  }
  if (!planning) return { output: report, status: 0 };
  if ((input['accept-risk'] ?? []).some(id => !report.risks.some(risk => risk.id === id))) {
    throw new MaintenanceError('Unknown or inapplicable risk approval.');
  }
  if (report.blockers.length) return { output: report, status: 2 };
  const run = createRun(resolve(cache));
  const staged = report.mode === 'maintenance' ? stageCandidate(repo, candidate, run.directory) : null;
  const planPath = join(run.directory, 'plan.json');
  const plan = { ...report, run_id: run.id, staged };
  const content = `${JSON.stringify(plan, null, 2)}\n`;
  writeFileSync(planPath, content, { mode: 0o600, flag: 'wx' });
  return { output: { ...plan, plan_path: planPath, plan_sha256: digest(content) }, status: report.ready ? 0 : 2 };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    if (process.getuid() === 0) throw new MaintenanceError('Run maintenance analysis as the maintainer, not root.');
    const input = options(process.argv.slice(2));
    if (input.mode === 'build-limine') {
      await buildLimineSet(input, defaultCache());
    } else {
      const { output, status } = input.notify ? await inspectAndNotify(input, {
        analyze, archPreflight, readPackages, installedIdentity, cache: defaultCache(),
      }) : await analyze(input);
      process.stdout.write(`${JSON.stringify(output, null, 2)}\n`);
      process.exitCode = status;
    }
  } catch (error) {
    console.error(`Maintenance: ${error.message}`);
    process.exitCode = error.status ?? 6;
  }
}
