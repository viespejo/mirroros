import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const read = file => readFileSync(new URL(file, shell), 'utf8');
const model = vm.createContext({});
vm.runInContext(read('panels/tailscale/Model.js'), model);
const widget = read('bar/widgets/Tailscale.qml');
const plain = value => JSON.parse(JSON.stringify(value));
const state = (backend, prefs = { OperatorUser: 'tester' }, fields = {}) =>
  model.snapshot('active', JSON.stringify({ BackendState: backend, ...fields }), JSON.stringify(prefs), 'tester');
const offered = (unit, snapshot, vpn = 'clear') => Object.keys(model.actions(unit, snapshot, vpn))
  .filter(action => model.actions(unit, snapshot, vpn)[action]);

test('systemd gates all Tailscale reads, including when its state is unknown', () => {
  for (const [systemd, expected] of [['inactive\n', 'stopped'], ['failed', 'stopped'], ['activating', 'changing'],
    ['deactivating', 'changing'], ['', 'unknown'], ['active\n', 'active']]) {
    assert.equal(model.unitState(systemd), expected);
    assert.equal(model.queries(expected).length, expected === 'active' ? 2 : 0);
  }
  assert.deepEqual(plain(model.queries('active')), [
    ['timeout', '5', 'tailscale', 'status', '--json'], ['timeout', '5', 'tailscale', 'debug', 'prefs'],
  ]);
  assert.match(widget, /Model\.queries\(root\.unit\)\s+if \(!commands\.length\) return\s+root\.readsPending = 2\s+statusProc\.command = commands\[0\]/);
  assert.match(widget, /root\.state\.exitActive \? Commons\.Color\.bar\.active/);
  assert.match(widget, /opacity: root\.state\.state === "connected" \? 1 : 0\.45/);
});

test('maps backend state and expired keys without conflating service and connection state', () => {
  for (const [backend, expected] of [['NeedsLogin', 'login'], ['NeedsMachineAuth', 'approval'],
    ['Stopped', 'disconnected'], ['Starting', 'starting'], ['Running', 'connected'], ['NoState', 'unavailable']]) {
    assert.equal(state(backend).state, expected);
  }
  assert.equal(state('Running', undefined, { Self: { KeyExpired: true } }).state, 'login');
  assert.equal(state('Running', undefined, { ExitNodeStatus: {} }).exitActive, true);
  assert.equal(state('Stopped', undefined, { ExitNodeStatus: {} }).exitActive, false);
  assert.equal(model.snapshot('stopped', '{"ExitNodeStatus":{}}', '{}', 'tester').exitActive, false);
  assert.equal(model.snapshot('active', 'invalid', 'invalid', 'tester').state, 'unavailable');
});

test('maps service, operator, login and connection actions; does not replace another operator', () => {
  assert.deepEqual(offered('stopped', state('Running')), ['start']);
  assert.deepEqual(offered('unknown', state('Running')), []);
  assert.deepEqual(offered('active', state('Running', {})), ['stop', 'allow']);
  assert.deepEqual(offered('active', state('Running', { OperatorUser: 'other' })), ['stop']);
  assert.deepEqual(offered('active', state('NeedsLogin')), ['stop', 'login']);
  assert.deepEqual(offered('active', state('NeedsMachineAuth')), ['stop']);
  assert.deepEqual(offered('active', state('Running')), ['stop', 'disconnect', 'exit']);
  assert.deepEqual(offered('active', state('Stopped')), ['stop', 'connect']);
});

test('shows service control first and tailnet control only when available', () => {
  const controls = (unit, snapshot) => plain(model.rows(unit, snapshot, 'clear')
    .filter(row => row.action && row.action !== 'exit' && !row.peer).map(row => [row.action, row.text]));
  assert.deepEqual(controls('stopped', state('Running')), [['start', 'Start service']]);
  for (const [snapshot, action] of [
    [state('Running', {}), ['allow', 'Allow control']],
    [state('NeedsLogin'), ['login', 'Log in']],
    [state('Stopped'), ['connect', 'Connect']],
    [state('Running'), ['disconnect', 'Disconnect']],
  ]) assert.deepEqual(controls('active', snapshot), [['stop', 'Stop service'], action]);
  assert.deepEqual(controls('active', state('Running', { OperatorUser: 'other' })), [['stop', 'Stop service']]);
  assert.match(widget, /\? "SERVICE" : "TAILNET"/);
  assert.match(widget, /ToggleSwitch \{\s+id: actionSwitch\s+visible: actionRow\.toggleAction\s+checked: actionRow\.serviceAction \? root\.unit === "active" : root\.state\.state === "connected"/);
  assert.match(widget, /id: actionSwitch[\s\S]*?anchors\.right: parent\.right/);
  assert.match(widget, /id: actionButton\s+visible: !actionRow\.toggleAction\s+anchors\.right: parent\.right[\s\S]*?anchors\.rightMargin: actionSwitch\.cursorPad/);
});

test('exit-node choices are blocked by a VPN or an unavailable VPN status', () => {
  const connected = state('Running', undefined, { ExitNodeStatus: {} });
  assert.equal(model.vpnState(0, 'ethernet\nvpn\n'), 'active');
  assert.equal(model.vpnState(0, 'wireguard\n'), 'active');
  assert.equal(model.vpnState(0, 'wifi\n'), 'clear');
  assert.equal(model.vpnState(1, 'wifi\n'), 'unknown');
  for (const vpn of ['active', 'unknown']) {
    assert.deepEqual(offered('active', connected, vpn), ['stop', 'disconnect']);
    assert.equal(model.rows('active', connected, vpn).some(row => row.action === 'exit'), false);
  }
  const direct = snapshot => plain(model.rows('active', snapshot, 'clear').find(row => row.action === 'exit' && row.value === ''));
  assert.deepEqual(direct(connected), { action: 'exit', text: 'Direct internet', value: '', selected: false });
  const eligible = state('Running', undefined, { Peer: {
    one: { HostName: 'example', Online: true, ExitNodeOption: true, TailscaleIPs: ['100.64.0.10'] },
  } });
  assert.equal(direct(eligible).selected, true);
  assert.match(widget, /exitVpnProc\.running = true/);
  assert.match(widget, /Model\.actions\(root\.unit, root\.state, root\.vpn\)\.exit/);
});

test('keeps peer name, DNS and IP copy values and offers only online, eligible non-Mullvad peers', () => {
  const data = state('Running', {}, { Peer: {
    one: { HostName: 'localhost', DNSName: 'sample.example.test.', OS: 'linux', TailscaleIPs: ['100.64.0.10', 'fd7a:115c:a1e0::10'], Online: true, ExitNodeOption: true },
    two: { HostName: 'Offline', TailscaleIPs: ['100.64.0.12'], Online: false, ExitNodeOption: true },
    three: { HostName: 'Private relay', DNSName: 'relay.mullvad.ts.net.', TailscaleIPs: ['100.64.0.13'], Online: true, ExitNodeOption: true },
  } });
  assert.deepEqual(plain(data.exits.map(peer => peer.exit)), ['100.64.0.10']);
  const machines = model.rows('active', data, 'clear').filter(row => row.action === 'machine');
  assert.deepEqual(plain(machines.map(row => [row.peer.name, row.peer.offline])), [['Offline', true], ['sample', false]]);
  assert.deepEqual(plain(model.copyOptionsFor(machines[0].peer)), [
    { kind: 'Name', value: 'Offline' }, { kind: 'IP', value: '100.64.0.12' },
  ]);
  assert.deepEqual(plain(model.copyOptionsFor(machines[1].peer)), [
    { kind: 'Name', value: 'sample' }, { kind: 'DNS', value: 'sample.example.test' },
    { kind: 'IP', value: '100.64.0.10' }, { kind: 'IP', value: 'fd7a:115c:a1e0::10' },
  ]);
  assert.equal(model.osIcon(machines[1].peer.os), '󰌽');
  assert.notEqual(model.osIcon('android'), model.osIcon(''));
  const local = state('Running', {}, { Self: { HostName: 'local-example' } });
  assert.equal(local.selfName, 'local-example');
  assert.equal(local.machines[0].offline, false);
});

test('retains the upstream hero, grouped sections, and keyboard copy menu', () => {
  assert.match(widget, /PanelHero \{[\s\S]*title: root\.state\.selfName/);
  assert.match(widget, /ExitNodeRow \{\s+visible: !!peer[\s\S]*PanelSectionHeader \{\s+visible: [^\n]+\n\s+text: "EXIT NODES"/);
  assert.match(widget, /visible: exitNodeRow\.activeExitNode\s+text: "✓"/);
  assert.match(widget, /ListView \{\s+id: peerList[\s\S]*height: Math\.min\(contentHeight, Style\.space\(300\)\)[\s\S]*interactive: contentHeight > height[\s\S]*policy: Controls\.ScrollBar\.AsNeeded/);
  assert.match(widget, /PanelSeparator \{[\s\S]*PanelSectionHeader \{\s+text: .*"MACHINES"/);
  assert.match(widget, /component PeerRow: CursorSurface \{[\s\S]*Model\.osIcon\(peer \? peer\.os : ""\)/);
  assert.match(widget, /peerRow\.offline \? " · offline" : ""/);
  assert.match(widget, /else if \(peerList\.currentItem\) peerList\.currentItem\.openCopyMenu\(\)/);
  assert.match(widget, /choose\(root\.copyOptions\[root\.copyIndex\]\)/);
});

test('confirms successful clipboard copies on the matching machine only', () => {
  const peer = model.machine({ ID: 'peer-id', HostName: 'Example', Online: true });
  assert.equal(peer.key, model.machine({ ID: 'peer-id', HostName: 'Renamed', Online: false }).key);
  assert.match(widget, /id: copyProc\s+onExited: function\(code\) \{\s+if \(code !== 0 \|\| !root\.opened\) return\s+root\.copiedPeerKey = root\.pendingCopyKey/);
  assert.match(widget, /id: copyIndicatorTimer\s+interval: 1000\s+onTriggered: root\.copiedPeerKey = ""/);
  assert.match(widget, /root\.copiedPeerKey === peerRow\.peer\.key \? "✓"/);
  assert.doesNotMatch(widget, /Copied to clipboard/);
});

test('builds argv for every action and never starts a shell or invokes sudo or pkexec', () => {
  const commands = {
    start: ['systemctl', 'start', 'tailscaled.service'],
    stop: ['systemctl', 'stop', 'tailscaled.service'],
    allow: ['systemctl', 'start', 'mirroros-tailscale-operator@tester.service'],
    login: ['timeout', '120', 'tailscale', 'up'],
    connect: ['timeout', '15', 'tailscale', 'up'],
    disconnect: ['timeout', '15', 'tailscale', 'down'],
    exit: ['timeout', '10', 'tailscale', 'set', '--exit-node=100.64.0.10'],
    copy: ['wl-copy', '--', '100.64.0.10'],
  };
  for (const [action, expected] of Object.entries(commands))
    assert.deepEqual(plain(model.command(action, 'tester', '100.64.0.10')), expected);
  assert.deepEqual(plain(model.command('allow', '../invalid')), []);
  assert.deepEqual(plain(model.browserCommand('  https://login.example.test/a?x=1&y=2')), ['mirroros-launch', '-t', 'service', '-p', 'Type=exec', '--', 'xdg-open', 'https://login.example.test/a?x=1&y=2']);
  assert.deepEqual(plain(model.browserCommand('file:///etc/passwd')), []);
  assert.doesNotMatch(widget + read('panels/tailscale/Model.js'), /\b(pkexec|sudo|bash)\b|--accept-routes/);
  assert.match(widget, /interval: 15000[\s\S]*Could not get a Tailscale login link/);
});

test('login link timeout leaves the panel open with a failure message', () => {
  const timer = widget.match(/id: authTimer\s+interval: 15000\s+onTriggered: \{([^}]+)\}/)[1];
  const exit = widget.match(/id: loginProc[\s\S]*?onExited: function\(code\) \{([^}]+)\}/)[1];
  const root = { pending: 'login', authOpened: false, authTimedOut: false, finishAction(message) { this.feedback = message; } };
  const loginProc = { running: true };
  const authTimer = { stop() {} };
  vm.runInNewContext(timer, { root, loginProc });
  assert.equal(loginProc.running, false);
  vm.runInNewContext(`(function(code) { ${exit} })(0)`, { root, authTimer });
  assert.equal(root.feedback, 'Could not get a Tailscale login link');
});

test('login browser launch closes the panel on success only', () => {
  const exit = widget.match(/id: browserProc\s+onExited: function\(code\) \{([^}]+)\}/)[1];
  const root = { closed: false, close() { this.closed = true; } };
  vm.runInNewContext(exit, { root, code: 1 });
  assert.equal(root.closed, false);
  assert.equal(root.feedback, 'Could not open a web browser');
  vm.runInNewContext(exit, { root, code: 0 });
  assert.equal(root.closed, true);
});

test('Stop stays available during login and cancels the wait before stopping the service', () => {
  assert.match(widget, /return !!pending && !\(pending === "login" && action === "stop"\)/);
  assert.match(widget, /var cancelLogin = pending === "login" && action === "stop"\s+pending = action\s+if \(cancelLogin\) \{\s+authTimer\.stop\(\)\s+loginProc\.running = false/);
  assert.match(widget, /id: loginProc[\s\S]*?onExited: function\(code\) \{\s+if \(root\.pending !== "login"\) return/);
  assert.match(widget, /busy: root\.actionBusy\(actionRow\.modelData\.action\)/);
});

test('successful Stop discards only the session marker using the captive-portal lock', () => {
  assert.deepEqual(plain(model.discardCommand('')), []);
  assert.deepEqual(plain(model.discardCommand('/')), []);
  assert.deepEqual(plain(model.discardCommand('/run/user/mock')), [
    'flock', '-x', '-w', '10', '/run/user/mock/mirroros-tailscale-exit-node.lock',
    'rm', '-f', '--', '/run/user/mock/mirroros-tailscale-exit-node.paused',
  ]);
  assert.match(widget, /if \(root\.pending === "stop" && code === 0\) \{\s+root\.unit = "stopped"\s+var argv = Model\.discardCommand/);
});
