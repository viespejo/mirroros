import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const fixesPath = 'capabilities/system/maintenance/upstream-fixes.json';
const installedTree = fileURLToPath(new URL('../../../', import.meta.url));
const readJson = path => JSON.parse(readFileSync(path, 'utf8'));

function machineValue(name) {
  try { return readFileSync(join('/sys/class/dmi/id', name), 'utf8').trim(); } catch { return null; }
}

async function download(url, fetchUrl) {
  const response = await fetchUrl(url, { signal: AbortSignal.timeout(15_000) });
  if (!response.ok) throw new Error('HTTP error');
  return response.text();
}

async function issueState(url, fetchUrl) {
  try {
    const [, host, project, number] = /^(https:\/\/[^/]+)\/(.+)\/-\/issues\/(\d+)$/.exec(url);
    const { state } = JSON.parse(await download(
      `${host}/api/v4/projects/${encodeURIComponent(project)}/issues/${number}`, fetchUrl));
    return { url, state: ['opened', 'closed'].includes(state) ? state : 'unavailable' };
  } catch {
    return { url, state: 'unavailable' };
  }
}

// The offered kernel, even if held, or the installed one when there is no newer version.
function kernelVersion(arch, inventory) {
  const offered = [...arch.updates, ...(arch.held ?? [])].find(({ name }) => name === 'linux')?.candidate;
  return offered ?? inventory.installed.find(({ name }) => name === 'linux')?.version ?? null;
}

async function kernelState({ path, anchor, marker }, version, fetchUrl) {
  try {
    const [, release] = /^(\d+(?:\.\d+)+)\.arch\d+-\d+$/.exec(version);
    const source = await download(`https://raw.githubusercontent.com/gregkh/linux/v${release}/${path}`, fetchUrl);
    // Without the anchor this is not the expected source, for example an error page.
    return { version, state: !source.includes(anchor) ? 'unavailable' : source.includes(marker) ? 'included' : 'absent' };
  } catch {
    return { version, state: 'unavailable' };
  }
}

// Reports the watched upstream fixes of the matching target. Another machine makes no request.
export async function upstreamFixes({ arch, inventory }, {
  tree = installedTree, readMachine = machineValue, fetchUrl = fetch,
} = {}) {
  const applicable = readJson(join(tree, fixesPath)).fixes.filter(({ target }) => {
    const { dmi } = readJson(join(tree, 'targets', target, 'target.json')).identity;
    return Object.entries(dmi).every(([name, value]) => readMachine(name) === value);
  });
  return Promise.all(applicable.map(async ({ id, title, guide, issues, kernel }) => ({
    id, title, guide,
    issues: await Promise.all(issues.map(url => issueState(url, fetchUrl))),
    kernel: await kernelState(kernel, kernelVersion(arch, inventory), fetchUrl),
  })));
}
