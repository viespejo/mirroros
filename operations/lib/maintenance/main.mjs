import { lstatSync, readFileSync, readlinkSync, realpathSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { archNews, archPreflight, readPackages } from './preflight.mjs';
import { classifyPackages, makeDecisions, reviewRetirements } from './changes.mjs';
import { buildLimineSet, inspectLimineSet } from './limine.mjs';
import { inspectHyprlockSet, reuseHyprlockLocker } from './hyprlock.mjs';
import { inspectAndNotify } from './notify.mjs';
import { packageScope, registryPath, resolveRegistry } from './registry.mjs';
import { commitPattern, createRun, digest, execute, MaintenanceError, repository, revisionRange, stageCandidate, validateCandidate } from './revision.mjs';

const base = '/usr/local/lib/mirroros';
const defaultCache = () => join(process.env.XDG_CACHE_HOME || join(homedir(), '.cache'), 'mirroros', 'maintenance');
const installedRegistry = fileURLToPath(new URL(`../../../${registryPath}`, import.meta.url));
const bootLayoutHelper = fileURLToPath(new URL('../maintenance-root.sh', import.meta.url));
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

export function installedRunnerSupports(active, action, root = '/', run = execute) {
  if (active.legacy || !/^(?:[0-9a-f]{40}|(?:installer|legacy)-[a-zA-Z0-9]{10})$/.test(active.revision ?? '')) return false;
  const installation = join(root, base);
  const runner = join(installation, 'revisions', active.revision, 'operations', 'maintenance');
  try {
    if (readlinkSync(join(installation, 'current')) !== `revisions/${active.revision}` || realpathSync(runner) !== runner) return false;
    for (let path = runner; ; path = dirname(path)) {
      const info = lstatSync(path);
      if (info.uid !== 0 || (info.mode & 0o022) !== 0 || (path === runner ? !info.isFile() : !info.isDirectory())) return false;
      if (path === '/') break;
    }
    const result = run(runner, ['capabilities']);
    if (result.status !== 0 || result.stderr?.trim()) return false;
    const advertised = JSON.parse(result.stdout);
    const missing = advertised.missing_tools ?? [];
    if (advertised.schema_version !== 1 || !Array.isArray(advertised.actions) || !advertised.actions.includes(action) ||
        !Array.isArray(missing) || !missing.every(tool => typeof tool === 'string') ||
        readlinkSync(join(installation, 'current')) !== `revisions/${active.revision}`) return false;
    return { missing, preparePacutils: advertised.actions.includes('prepare-pacutils') };
  } catch { return false; }
}

export function describeRunnerBridge(approved, root = '/', run = execute) {
  if (!/^[0-9a-f]{64}$/.test(approved)) return null;
  const launcher = join(root, base, 'runner-bridge/maintenance-runner-bridge');
  try {
    for (let path = launcher; ; path = dirname(path)) {
      const info = lstatSync(path);
      if (info.uid !== 0 || (info.mode & 0o022) !== 0 || (path === launcher ? !info.isFile() : !info.isDirectory())) return null;
      if (path === '/') break;
    }
    const result = run(launcher, ['describe', '--release-sha256', approved]);
    if (result.status !== 0 || result.stderr?.trim() || digest(result.stdout) !== approved) return null;
    return JSON.parse(result.stdout);
  } catch { return null; }
}

function installedBootLayout(run = execute) {
  const result = run('/usr/bin/bash', ['-pc', 'source "$1" && maintenance_boot_layout "" plan', 'bash', bootLayoutHelper]);
  const layout = result.stdout.trim();
  return result.status === 0 && ['systemd-boot', 'limine', 'ambiguous'].includes(layout) ? layout : 'unknown';
}

function previewPacutils(run = execute) {
  const result = run('pacman', ['-Sp', '--needed', '--print-format', '%r/%n %v', '--', 'extra/pacutils']);
  if (result.status !== 0 || result.stderr?.trim()) return null;
  return /^extra\/pacutils ([A-Za-z0-9@._+:-]+)$/.exec(result.stdout.trim())?.[1] ?? null;
}

const hyprlockDiagnostic = text => /libhyprgraphics\.so=\d+-64/.test(text) && /\bhyprlock-mirroros\b/.test(text);

function options(args) {
  const [mode, ...rest] = args;
  if (!['inspect', 'plan', 'build-limine', 'prepare-hyprlock'].includes(mode)) {
    throw new MaintenanceError('Expected inspect, plan, build-limine, or prepare-hyprlock.');
  }
  let values;
  try {
    ({ values } = parseArgs({ args: rest, options: {
      checkout: { type: 'string' }, candidate: { type: 'string' }, 'accept-risk': { type: 'string', multiple: true },
      'limine-set': { type: 'string' }, 'hyprlock-set': { type: 'string' }, 'reuse-set': { type: 'string' },
      'reuse-from': { type: 'string' }, 'runner-bridge': { type: 'string' }, notify: { type: 'boolean' },
    } }));
  } catch (error) { throw new MaintenanceError(error.message); }
  if ((mode !== 'inspect' && (!values.checkout || !values.candidate)) || (values.candidate && !values.checkout)) {
    throw new MaintenanceError('Specify --checkout PATH and an explicit --candidate COMMIT.');
  }
  if (mode !== 'plan' && (values['accept-risk'] || values['limine-set'] !== undefined || values['hyprlock-set'] !== undefined)) {
    throw new MaintenanceError('Risk approvals and explicit package sets are only valid for plan.');
  }
  if (values['runner-bridge'] !== undefined && (mode !== 'plan' || !/^[0-9a-f]{64}$/.test(values['runner-bridge']) || values['hyprlock-set'] !== undefined)) {
    throw new MaintenanceError('Use --runner-bridge with plan, an exact staged release SHA-256, and no Hyprlock set.');
  }
  if (values['reuse-set'] !== undefined && !['build-limine', 'prepare-hyprlock'].includes(mode)) {
    throw new MaintenanceError('Use --reuse-set only with build-limine or prepare-hyprlock.');
  }
  if (values['reuse-from'] !== undefined && (mode !== 'prepare-hyprlock' || !commitPattern.test(values['reuse-from']))) {
    throw new MaintenanceError('Use --reuse-from with prepare-hyprlock and an explicit full source commit ID.');
  }
  if (mode === 'prepare-hyprlock' && !values['reuse-set']) {
    throw new MaintenanceError('Specify --reuse-set PATH for a trusted candidate-bound Hyprlock replacement.');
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
  supports = installedRunnerSupports, reviewHyprlock = inspectHyprlockSet, readPacutils = previewPacutils,
  describeBridge = describeRunnerBridge, readBootLayout = installedBootLayout,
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
  const bootLayout = next.some(entry => packageScope(entry) === 'boot-limine') ? readBootLayout() : undefined;
  const packages = classifyPackages(inventory, previous, next, { bootLayout });
  const hyprlockSet = input['hyprlock-set'];
  const bridgeDigest = input['runner-bridge'];
  const unresolved = state?.phase === 'running' || (state?.phase === 'failed' && state.safe_retry !== true && state.status !== 2);
  const additionsKind = 'arch-upgrade-hyprlock-additions';
  const support = planning && !unresolved && bridgeDigest === undefined && hyprlockSet === undefined && candidate && supports(active, additionsKind);
  const missing = support?.missing ?? [];
  const automatic = Boolean(support && missing.length === 0);
  const recipe = next.find(entry => entry.name === 'hyprlock-mirroros');
  let review;
  if (hyprlockSet !== undefined) {
    review = context => reviewHyprlock({ ...context, directory: hyprlockSet, candidate, recipe });
  } else if (automatic) {
    review = context => {
      if (!hyprlockDiagnostic(context.diagnostic)) return undefined;
      const directory = resolve(cache, 'hyprlock-lockers', candidate);
      if (!lstatSync(join(directory, 'hyprlock-set.json'), { throwIfNoEntry: false })?.isFile()) {
        return { state: 'locker-artifact-required', detail: 'No reviewed Hyprlock replacement for this candidate is available. Maintainer artifact preparation is required.' };
      }
      return reviewHyprlock({ ...context, directory, candidate, recipe, prepare: { root: resolve(cache, 'hyprlock-sets', candidate) } });
    };
  }
  arch ??= readArch(undefined, review);
  const needsTools = support && missing.length > 0 && arch.available && arch.blockers?.length === 1 &&
    arch.blockers[0].id === 'arch-transaction-resolution' && hyprlockDiagnostic(arch.blockers[0].detail);
  const pacutils = needsTools && missing.length === 1 && missing[0] === 'pactrans' && support.preparePacutils &&
    !inventory.installed.some(({ name }) => name === 'pacutils') ? readPacutils() : null;
  const prepared = automatic && arch.blockers?.length === 1 && arch.blockers[0].id === 'arch-transaction-resolution' &&
    arch.hyprlock_review?.state === 'prepared-additions' && arch.hyprlock_review.candidate === candidate &&
    arch.hyprlock_review.action?.kind === additionsKind &&
    !arch.hyprlock_review.action.packages.some(({ name }) => packages.user_managed.some(entry => entry.name === name));
  const coordinated = prepared ? arch.hyprlock_review.action : null;
  if (coordinated) arch = { ...arch, resolved_blocker: arch.blockers[0], blockers: [] };
  const needsAdditionsRunner = planning && arch.additions?.length && !supports(active, 'arch-upgrade-additions');
  const bridge = needsAdditionsRunner && bridgeDigest !== undefined && !active.legacy &&
    (state === null || state.phase === 'success') && describeBridge(bridgeDigest);
  const bridgeMatches = bridge?.schema_version === 1 && bridge.plan_schema_version === 1 &&
    bridge.action === 'arch-upgrade-additions' && bridge.candidate === candidate && bridge.active_revision === active.revision;
  if (needsAdditionsRunner && !bridgeMatches) {
    arch = { ...arch, blockers: [...arch.blockers, { id: 'arch-additions-runner-unsupported',
      detail: 'The full Arch upgrade needs new dependencies, but the active runner cannot apply an approved additions action.' }] };
  }
  const retirements = range.complete ? reviewRetirements(repo, active.commit, candidate) : { files: [], packages: [], complete: false };
  const browser = packages.mirroros_managed.find(entry => entry.name === 'google-chrome' && entry.action === 'chrome');
  const chrome = !input.notify && arch.available && browser?.applicable ? checkChrome(browser.installed) : null;
  const decisions = makeDecisions({ active, candidate, range, arch, news, packages, retirements, chrome, bootLayout,
    approvals: input['accept-risk'] ?? [] });
  if (pacutils) {
    Object.assign(decisions, { mode: 'preparation', actions: [{ kind: 'prepare-pacutils', version: pacutils }],
      blockers: [], risks: [], migrations: [], restart: 'none', ready: true });
  } else if (needsTools) {
    decisions.blockers.push({ id: 'hyprlock-runner-tools-missing',
      detail: `The installed runner implements coordinated Hyprlock additions but is missing: ${missing.join(', ')}. No exact pacutils-only preparation was available from the existing sync databases.` });
    decisions.actions = [];
    decisions.ready = false;
  } else if (coordinated) {
    decisions.actions = decisions.actions.map(action => action.kind === 'arch-upgrade' ? coordinated : action.kind === 'configure'
      ? { ...action, packages: action.packages.filter(name => name !== 'hyprlock-mirroros') } : action);
    decisions.risks = decisions.risks.filter(risk => risk.id !== 'recipe-drift-hyprlock-mirroros');
    decisions.restart = 'reboot-required';
    decisions.ready = !decisions.blockers.length && decisions.risks.every(risk => risk.accepted);
  } else if (automatic && arch.hyprlock_review) {
    const review = arch.hyprlock_review;
    decisions.blockers.push({ id: review.state === 'locker-artifact-required' ? 'hyprlock-local-artifact-required' : 'hyprlock-preparation-blocked',
      detail: review.detail ?? 'Could not produce a supported coordinated Hyprlock additions action.' });
    decisions.actions = [];
    decisions.ready = false;
  }
  // Match the privileged writer's gate on the published state. It rechecks under lock.
  if (unresolved) {
    decisions.blockers.unshift({ id: 'maintenance-attempt-unresolved',
      detail: 'The recorded maintenance attempt blocks a new apply. Use maintenance recover and follow the maintenance recovery procedure before starting another run.' });
    decisions.actions = [];
    decisions.ready = false;
  }
  let bridgeBinding;
  if (bridgeDigest !== undefined) {
    if (bridgeMatches && decisions.actions[0]?.kind === 'arch-upgrade-additions') {
      bridgeBinding = { runner_bridge: { manifest_sha256: bridgeDigest } };
    } else {
      decisions.blockers.push({ id: 'runner-bridge-unavailable',
        detail: 'The staged runner bridge does not authorize this ordinary additions plan and installed baseline.' });
      decisions.actions = [];
      decisions.ready = false;
    }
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
      detail: 'The transaction was resolved for review only. An explicit --hyprlock-set review cannot authorize a coordinated apply.' }
      : { id: review?.state === 'additions-blocked' ? 'hyprlock-dependency-additions' : 'hyprlock-review-blocked',
        detail: review?.detail ?? 'The prerequisite official transaction blocker was not demonstrated.' });
    decisions.actions = [];
    decisions.ready = false;
  }
  const report = { schema_version: 1, ...installation, candidate, refs, range, arch, news, packages, chrome, retirements,
    ...decisions, ...bridgeBinding, ...(arch.available && bootLayout ? { boot_layout: bootLayout } : {}) };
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
    } else if (input.mode === 'prepare-hyprlock') {
      const repo = repository(input.checkout);
      validateCandidate(repo, input.candidate, true);
      const from = input['reuse-from'] ?? input.candidate;
      validateCandidate(repo, from, false);
      const registry = readJson(installedRegistry);
      const recipeFor = commit => resolveRegistry(repo, commit, registry, { required: true })
        .find(entry => entry.name === 'hyprlock-mirroros');
      const path = reuseHyprlockLocker({ source: resolve(input['reuse-set']), candidate: input.candidate, recipe: recipeFor(input.candidate),
        from, sourceRecipe: recipeFor(from), root: resolve(defaultCache(), 'hyprlock-lockers') });
      process.stdout.write(`${path}\n`);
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
