import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';

const root = new URL('../../../', import.meta.url);
const utilities = new URL('capabilities/workflow/utilities/', root);
const read = (file, base = utilities) => readFileSync(new URL(file, base), 'utf8');

test('About logo is the shared MirrorOS symbol scaled three times in each dimension', () => {
  const symbol = read('install/confirmation/symbol.txt', root).trimEnd().split('\n');
  const expected = symbol.flatMap((row) => Array(3).fill([...row].map((cell) => cell.repeat(3)).join('')));
  const logo = read('about-logo.txt');
  assert.equal(logo, `${expected.join('\n')}\n`);
  assert.equal(expected.length, 24);
  assert.equal(Math.max(...expected.map((row) => [...row].length)), 48);
});

test('About uses a dedicated strict JSON configuration with MirrorOS data', () => {
  const text = read('about.jsonc');
  const { logo, modules } = JSON.parse(text);
  assert.doesNotMatch(text, /omarchy/i);
  assert.equal(logo.source, '/usr/share/mirroros/utilities/about-logo.txt');
  assert.notEqual(modules[0], 'break');
  assert.notEqual(modules.at(-1), 'break');
  assert.equal(modules.find(({ key }) => key === '│ OS').text, 'echo MirrorOS');
  assert.deepEqual(modules.filter(({ type }) => type === 'cpu').map(({ format }) => format),
    ['{name} ({cores-logical})']);
  assert.ok(modules.some(({ type }) => type === 'uptime'));
  for (const { format } of modules.filter(({ type }) => type === 'custom')) {
    assert.equal([...format.replace(/^\x1b\[90m/, '')].length, 54);
  }
});

test('About reports the Foot font from the MirrorOS defaults unless the user sets one', () => {
  const row = JSON.parse(read('about.jsonc')).modules.find(({ key }) => key === '│ Terminal font');
  const defaults = new URL('capabilities/desktop/terminal/defaults.ini', root).pathname;
  const config = mkdtempSync(path.join(tmpdir(), 'mirroros-about-'));
  const font = () => spawnSync('sh', ['-c', row.text.replace('/usr/share/mirroros/foot/defaults.ini', defaults)],
    { encoding: 'utf8', env: { ...process.env, XDG_CONFIG_HOME: config } }).stdout;
  try {
    const [, name, size] = readFileSync(defaults, 'utf8').match(/^font=([^:]+):size=(\d+)$/m);
    assert.equal(font(), `${name} (${size}pt)\n`);
    mkdirSync(path.join(config, 'foot'));
    writeFileSync(path.join(config, 'foot/foot.ini'), 'include=/defaults.ini\n[main]\nfont=Iosevka:size=13\n');
    assert.equal(font(), 'Iosevka (13pt)\n');
  } finally {
    rmSync(config, { recursive: true });
  }
});

test('About skips the brief initial size, centers again when the terminal is resized while it waits, and a key closes it', () => {
  const bin = mkdtempSync(path.join(tmpdir(), 'mirroros-about-'));
  const driver = `
import fcntl, os, pty, re, select, struct, sys, termios, time
def resize(rows, cols): fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', rows, cols, 0, 0))
def wait(pattern):
    global out
    end = time.time() + 5
    while not re.search(pattern, out):
        if time.time() > end: sys.exit('missing %r in %r' % (pattern, out))
        if select.select([fd], [], [], 0.1)[0]: out += os.read(fd, 65536)
    draws.append(out.count(b'left='))
    out = b''
draws = []
out = b''
start, ready = os.pipe()
pid, fd = pty.fork()
if pid == 0:
    os.read(start, 1)
    os.execv(sys.argv[1], [sys.argv[1]])
resize(20, 70)
os.write(ready, b'x')
time.sleep(0.03)
resize(24, 80)
wait(rb'\\x1b\\[1;1Hleft=0;')
time.sleep(0.5)
resize(34, 130)
wait(rb'\\x1b\\[6;1Hleft=10;')
if draws != [1, 1]: sys.exit('unexpected draws: %r' % draws)
os.write(fd, b'x')
end = time.time() + 5
while time.time() < end:
    done, status = os.waitpid(pid, os.WNOHANG)
    if done: sys.exit(status)
    time.sleep(0.05)
os.kill(pid, 9)
sys.exit('a key did not close About')
`;
  try {
    // about passes: -c <config> --logo-padding-left <columns> [...]
    writeFileSync(path.join(bin, 'fastfetch'), '#!/usr/bin/bash\nprintf "left=%s;" "$4"\n');
    chmodSync(path.join(bin, 'fastfetch'), 0o755);
    const result = spawnSync('python3', ['-c', driver, new URL('about', utilities).pathname],
      { encoding: 'utf8', timeout: 20000, env: { ...process.env, HOME: bin, PATH: `${bin}:${process.env.PATH}` } });
    assert.equal(result.status, 0, result.stderr);
  } finally {
    rmSync(bin, { recursive: true });
  }
});

test('About menu launches Foot with the app id matched by the centered Hyprland rule', () => {
  const menu = read('capabilities/desktop/shell/menu/Menu.qml', root);
  const defaults = read('capabilities/desktop/compositor/providers/hyprland/defaults.lua', root);
  const launch = menu.match(/command === "about:open"\) \{\s*Quickshell\.execDetached\(\["mirroros-launch", "--", "foot", "--app-id=([^"]+)", "-e", "\/usr\/share\/mirroros\/utilities\/about"\]\)/);
  const rule = defaults.match(/hl\.window_rule\(\{\s*name = "mirroros-about",\s*match = \{ class = "\^([^"]+)\$" \},\s*float = true,\s*center = true,\s*(?:--[^\n]*\s*)?size = \{ "min\(1222, monitor_w-48\)", "min\(684, monitor_h-74\)" \},\s*\}\)/);
  assert.equal(launch?.[1], 'mirroros-about');
  assert.equal(rule?.[1], launch[1]);
});
