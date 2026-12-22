import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const source = new URL('../../../../capabilities/desktop/shell/panels/reel/Model.js', import.meta.url);
const model = {};
vm.runInNewContext(readFileSync(source, 'utf8'), model);
const plain = value => JSON.parse(JSON.stringify(value));

test('a live take takes priority over replay and background saves', () => {
  const replay = { armed: true };
  const saves = [{ file: '/video/take' }];
  for (const status of ['starting', 'recording', 'paused'])
    assert.equal(model.phase({ status, replay, saves }), status);
  assert.equal(model.phase({ status: 'finalizing' }), 'saving');
  assert.equal(model.phase({ status: 'idle', replay, saves }), 'saving');
  assert.equal(model.phase({ status: 'idle', replay }), 'armed');
  assert.equal(model.phase({ status: 'ready' }), 'idle');
  assert.equal(model.phase(null), 'unavailable');
  assert.equal(model.clock(65), '1:05');
});

test('quick actions follow take and replay state', () => {
  assert.equal(model.quickAction({ status: 'idle' }), 'select');
  assert.equal(model.quickAction({ status: 'recording' }), 'pause');
  assert.equal(model.quickAction({ status: 'recording', canPause: false }), '');
  assert.equal(model.quickAction({ status: 'paused' }), 'pause');
  assert.equal(model.quickAction({ replay: { armed: true } }), 'save');
  assert.equal(model.quickAction({ status: 'finalizing' }), '');
});

test('CLI arguments are explicit and a take path is a single literal argument', () => {
  assert.deepEqual(plain(model.command('status')), ['reel', 'status', '--json']);
  assert.deepEqual(plain(model.command('recent')), ['reel', 'recent', '--json', '--limit', '20']);
  assert.deepEqual(plain(model.command('webcams')), ['reel', 'webcams', '--json']);
  assert.deepEqual(plain(model.command('monitor')), ['reel', 'start', '--target', 'focused']);
  const path = '/videos/A $(whoami).reel';
  assert.deepEqual(plain(model.command('edit', path)), ['reel', 'edit', '--', path]);
  assert.deepEqual(plain(model.command('edit', '--help')), []);
  assert.deepEqual(plain(model.command('apply', { webcam: 'off' })), ['reel', 'config', 'apply', '{"webcam":"off"}']);
  assert.deepEqual(plain(model.command('shell')), []);
});

test('webcam preview only accepts the matching token on the recorder IPv4 loopback endpoint', () => {
  const preview = { url: 'http://127.0.0.1:49152/preview.mjpg?token=sample_token', token: 'sample_token',
    monitor: 'DP-1', target: { x: 10, y: 0, width: 1920, height: 1080 }, position: 'top-left' };
  const parse = patch => model.parseWebcamPreview(JSON.stringify({ ...preview, ...patch }));
  const valid = parse({});
  assert.equal(valid.monitor, 'DP-1');
  assert.equal(valid.url, preview.url);
  for (const host of ['localhost', '127.0.0.2', '[::1]', '127.0.0.1:49152@example.invalid'])
    assert.equal(parse({ url: preview.url.replace('127.0.0.1', host) }), null);
  for (const url of [preview.url.replace('49152', '65536'), preview.url.replace('/preview.mjpg', '/other'),
    preview.url + '&other=1', preview.url + '\n']) assert.equal(parse({ url }), null);
  assert.equal(parse({ token: 'wrong' }), null);
  assert.equal(parse({ target: { ...preview.target, width: 0 } }), null);
  assert.equal(parse({ monitor: '' }), null);
  const resting = model.webcamGeometry(valid, 1);
  const zoomed = model.webcamGeometry(valid, 2);
  assert.equal(resting.bubbleWidth, resting.bubbleHeight);
  assert.equal(zoomed.bubbleX, resting.bubbleX);
  assert.ok(zoomed.bubbleWidth < resting.bubbleWidth);
});

test('malformed and non-object JSON is rejected, and unusable rows are ignored', () => {
  for (const input of ['', '{', '[]', 'null', 'true']) assert.equal(model.parse(input), null);
  const data = model.parse('{"recordings":[null,{}, {"path":""}, {"path":"/videos/take"}]}');
  assert.deepEqual(plain(model.rows(data, 'recordings', 'path')), [{ path: '/videos/take' }]);
  assert.deepEqual(plain(model.rows(null, 'recordings', 'path')), []);
});

test('the pinned panel model preserves literal take paths and bounded paste', () => {
  const original = new URL('ReelModel.js', source);
  const port = {};
  vm.runInNewContext(readFileSync(original, 'utf8').replace(/^\.pragma library\n/, ''), port);
  const path = '/videos/A $(whoami).reel';
  assert.deepEqual(plain(port.playCommand(path)), ['reel', 'play', path]);
  assert.equal(port.pasteText('Rename me', 20).text, 'Rename me');
  assert.equal(port.pasteText('first\nsecond', 20).ok, false);
  assert.equal(port.pasteText('long', 3).ok, false);
});

test('the Reel port retains the upstream panel and integrates MirrorOS navigation', () => {
  const panel = readFileSync(new URL('../../bar/widgets/Reel.qml', source), 'utf8');
  assert.match(panel, /primaryActionRow[\s\S]+settingsTabRow[\s\S]+component TakeRow:/);
  assert.match(panel, /function openHistory\(\)[\s\S]+function openSettings\(\)/);
  assert.match(panel, /if \(cyclePages\) root\.cycleNav\(direction\)\s+else root\.switchPanel\(direction\)/);
  assert.match(panel, /yielding: root\.carryPending/);
  assert.doesNotMatch(panel, /Bridge\.js|updateEntryInline\(|omarchy-pkg-add/);
});
