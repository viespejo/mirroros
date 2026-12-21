import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const model = vm.createContext({});
vm.runInContext(readFileSync(new URL('panels/camera/Model.js', shell), 'utf8'), model);
const fixture = JSON.parse(readFileSync(new URL('../../../fixtures/camera/pw-dump.json', import.meta.url), 'utf8'));
const nodes = fixture.filter(node => node.info?.props).map(node => ({ id: node.id, properties: node.info.props }));
const plain = value => JSON.parse(JSON.stringify(value));

const video = (id, device, name, serial = String(id)) => ({ id, properties: {
  'media.class': 'Video/Source', 'api.v4l2.path': device, 'node.nick': name, 'object.serial': serial,
} });

test('only usable Video/Source nodes become candidates; IR nodes never become rows', () => {
  const candidates = model.candidates([...nodes, video(90, '/tmp/video0', 'Unsupported'),
    video(91, '/dev/video1/../video0', 'Invalid'), { id: 92 }]);
  const cameras = model.cameraRows(candidates, model.irIds('[41]'));
  assert.deepEqual(plain(cameras.map(row => [row.device, row.label])), [
    ['/dev/video0', 'Integrated Camera'], ['/dev/video4', 'Logitech C920s'],
  ]);
  assert.equal(model.cameraRows(candidates, model.irIds('[40,41,42]')).length, 0);
  for (const invalid of ['', 'null', '["41"]', '[-1]', '42', '{}']) assert.equal(model.irIds(invalid), null);
});

test('one row per device, with paths only when names repeat', () => {
  const candidates = model.candidates([video(3, '/dev/video8', 'Camera'), video(1, '/dev/video2', 'Camera'),
    video(2, '/dev/video2', 'Camera'), video(4, '/dev/video4', 'Other')]);
  assert.deepEqual(plain(model.cameraRows(candidates, []).map(row => row.label)),
    ['Camera · /dev/video2', 'Camera · /dev/video8', 'Other']);
});

test('restore targets only new identities, including replug with reused path and node id', () => {
  const original = video(1, '/dev/video2', 'Camera');
  const same = video(2, '/dev/video4', 'Other');
  const previous = model.candidates([original, same]);
  assert.equal(model.appeared(previous, model.candidates([same, original])).length, 0);
  assert.equal(model.appeared(previous, model.candidates([same])).length, 0);
  const replacement = video(1, '/dev/video2', 'Camera', '9');
  const next = model.candidates([same, replacement]);
  assert.deepEqual(plain(model.appeared(previous, next).map(camera => camera.device)), ['/dev/video2']);
  assert.equal(model.appeared([], next).length, 2);
});

test('cursor stays within current rows and preview uses fixed argv', () => {
  assert.equal(model.moveCursor(-1, -1, 3), 2);
  assert.equal(model.moveCursor(-1, 1, 3), 0);
  assert.equal(model.moveCursor(0, -1, 3), 0);
  assert.equal(model.moveCursor(2, 1, 3), 2);
  assert.equal(model.moveCursor(0, 1, 0), -1);
  const name = "Camera ' & \" $(text)";
  assert.deepEqual(plain(model.previewCommand('/owned/camera-control', { device: '/dev/video2', name })),
    ['/owned/camera-control', 'preview', '/dev/video2', name]);
  assert.equal(model.previewCommand('/owned/camera-control', { device: '/tmp/video2', name }).length, 0);
});

test('the shell shares event-driven discovery and the panel is hidden without cameras', () => {
  const state = readFileSync(new URL('panels/camera/CameraState.qml', shell), 'utf8');
  const widget = readFileSync(new URL('bar/widgets/Camera.qml', shell), 'utf8');
  assert.match(state, /nodeModel: Pipewire\.nodes/);
  assert.match(state, /node\.type === PwNodeType\.VideoSource/);
  assert.match(state, /onCameraSetChanged: Qt\.callLater\(classify\)/);
  assert.match(state, /ToplevelManager\.toplevels\.values/);
  assert.doesNotMatch(state + widget, /\bTimer\s*\{|wpctl|set-default/);
  assert.match(widget, /visible: cameras\.length > 0/);
  assert.match(widget, /active: .*cameraState\.previewRunning/);
});

const preview = vm.createContext({});
vm.runInContext('Object.hasOwn = undefined', preview);
vm.runInContext(readFileSync(new URL('camera-preview/Controls.js', shell), 'utf8'), preview);

test('preview batches only valid changes to writable controls and accepts driver defaults', () => {
  const controls = [
    { name: 'brightness', label: 'Brightness', type: 'int', min: -4, max: 10, step: 2, value: 4, default: 0 },
    { name: 'focus', label: 'Focus', type: 'bool', value: 1, default: 1 },
    { name: 'exposure', label: 'Exposure', type: 'menu', value: 3, default: 3,
      options: [{ value: 1, label: 'Manual' }, { value: 3, label: 'Auto' }] },
    { name: 'locked', label: 'Locked', type: 'int', min: 0, max: 10, step: 1, value: 3, default: 0, inactive: true },
  ].map(control => ({ inactive: false, options: [], ...control }));
  const parsed = preview.parse(JSON.stringify([...controls, { name: 'invalid' }]));
  assert.deepEqual(plain(parsed), controls);
  assert.equal(preview.parse('not JSON'), null);
  assert.equal(preview.parse('{}'), null);
  assert.equal(preview.changed(parsed[0]), true);
  assert.equal(preview.changed(parsed[1]), false);
  assert.deepEqual(plain(preview.batch(parsed, { brightness: 0, exposure: 1, focus: 0, locked: 0, unknown: 1 })),
    ['brightness=0', 'focus=0', 'exposure=1']);
  assert.deepEqual(plain(preview.batch(parsed, { brightness: 5, exposure: 2, focus: 1, locked: 0 })), []);
  assert.deepEqual(plain(preview.batch(parsed, Object.create({ focus: 0 }))), []);
});

test('preview keyboard navigation skips locked controls and adjustments stay within driver limits', () => {
  const slider = { type: 'int', value: 4, min: 0, max: 6, step: 2 };
  const rows = [{ inactive: true }, slider, { inactive: true }, { type: 'menu' }, { inactive: true }];
  assert.equal(preview.nextEditable(rows, -1, 1), 1);
  assert.equal(preview.nextEditable(rows, rows.length, -1), 3);
  assert.equal(preview.nextEditable(rows, 1, 1), 3);
  assert.equal(preview.nextEditable(rows, 3, 1), -1);
  assert.equal(preview.nextEditable(rows, 3, -1), 1);
  assert.equal(preview.nextEditable([], -1, 1), -1);
  assert.equal(preview.stepValue(slider, -1), 2);
  assert.equal(preview.stepValue(slider, 1), 6);
  assert.equal(preview.stepValue({ ...slider, value: 6 }, 1), null);
  assert.equal(preview.stepValue({ ...slider, inactive: true }, 1), null);
  assert.equal(preview.stepValue(rows[3], 1), null);
});

test('preview controls let the wheel scroll and camera selection releases the picker', () => {
  const row = readFileSync(new URL('camera-preview/ControlRow.qml', shell), 'utf8');
  const slider = readFileSync(new URL('Ui/PanelSlider.qml', shell), 'utf8');
  const widget = readFileSync(new URL('bar/widgets/Camera.qml', shell), 'utf8');
  assert.equal((row.match(/wheelEnabled: false/g) || []).length, 2);
  assert.match(slider, /property bool wheelEnabled: true/);
  assert.match(slider, /if \(!root\.wheelEnabled\) \{\s*wheel\.accepted = false\s*return/);
  assert.match(widget, /function selectCamera\(camera\) \{[\s\S]*?cameraState\.preview\(camera\)[\s\S]*?close\(\)/);
  assert.match(widget, /onActivateRequested: root\.selectCamera/);
  assert.match(widget, /onClicked: root\.selectCamera/);
  assert.match(widget, /return index >= 0 \? index : \(cameras\.length \? 0 : -1\)/);
  assert.match(widget, /hasCursor: index === root\.cursor/);
  assert.match(widget, /visible: row\.hasCursor/);
  assert.match(widget, /font\.bold: row\.hasCursor/);
});

test('preview refreshes control data without replacing the list model', () => {
  const qml = readFileSync(new URL('camera-preview/Preview.qml', shell), 'utf8');
  assert.match(qml, /id: controlsList[\s\S]*?model: root\.controls\.length\b/);
  assert.match(qml, /delegate: ControlRow \{\s+required property int index[\s\S]*?control: root\.controls\[index\]/);
});

test('preview restores saved controls once after a video frame without hiding the image on failure', () => {
  const qml = readFileSync(new URL('camera-preview/Preview.qml', shell), 'utf8');
  assert.match(qml, /onVideoFrameChanged\(\) \{\s+if \(!root\.restoreRequested && video\.videoSink\.videoSize\.width > 0\) \{\s+root\.restoreRequested = true\s+root\.restoreAfterFrame\(\)/);
  assert.match(qml, /function restoreAfterFrame\(\) \{\s+if \(!restoreRequested \|\| restoreStarted \|\| readControls\.running \|\| writeControls\.running\s+\|\| disconnected \|\| deviceIndex < 0\) return\s+restoreControls\.running = true\s+restoreStarted = true/);
  assert.match(qml, /id: restoreControls\s+command: \[root\.helper, "restore", root\.device\][\s\S]*?root\.restoreError = "Could not restore saved camera controls\."/);
  assert.match(qml, /VideoOutput \{[^}]*visible: !status\.visible/);
  assert.match(qml, /Text \{\s+visible: text\.length > 0\s+Layout\.fillWidth: true\s+text: root\.restoreError/);
});

test('camera resets distinguish the current row from a confirmed inline reset of all controls', () => {
  const qml = readFileSync(new URL('camera-preview/Preview.qml', shell), 'utf8');
  const row = readFileSync(new URL('camera-preview/ControlRow.qml', shell), 'utf8');
  assert.match(qml, /event\.key === Qt\.Key_R && event\.modifiers === Qt\.ShiftModifier[\s\S]*?beginReset\(\)/);
  assert.match(qml, /case Qt\.Key_R:[\s\S]*?Controls\.changed\(row\)[\s\S]*?queueValue\(row\.name, row\.default\)/);
  assert.match(qml, /confirmingReset = true\s+cancelReset\.forceActiveFocus\(\)/);
  assert.match(qml, /id: cancelReset[\s\S]*?KeyNavigation\.tab: confirmReset[\s\S]*?onClicked: root\.finishReset\(false\)/);
  assert.match(qml, /id: confirmReset[\s\S]*?KeyNavigation\.tab: cancelReset[\s\S]*?onClicked: root\.finishReset\(true\)/);
  assert.match(qml, /if \(confirmed\) runWrite\(\["reset-controls", device\]\)/);
  assert.doesNotMatch(qml, /\bDialog\s*\{/);
  assert.match(row, /tooltipText: "Reset to driver default \(r\)"[\s\S]*?visible: Controls\.changed\(root\.control\)[\s\S]*?onClicked: root\.edited\(root\.control\.default\)/);
});

test('preview keeps the image at its native aspect ratio next to compact contextual controls', () => {
  const qml = readFileSync(new URL('camera-preview/Preview.qml', shell), 'utf8');
  assert.match(qml, /minimumSize: Qt\.size\(640, 420\)\s+maximumSize: minimumSize/);
  assert.match(qml, /color: Commons\.Color\.background\s+VideoOutput \{[\s\S]*?fillMode: VideoOutput\.PreserveAspectFit/);
  assert.match(qml, /visible: root\.showControls\s+Layout\.preferredWidth: 220/);
  assert.match(qml, /controlsList\.activeFocus \? "j\/k Move.*root\.controlHint/);
});

test('preview matches the Qt camera id as text and does not fall back to another device', () => {
  const qml = readFileSync(new URL('camera-preview/Preview.qml', shell), 'utf8');
  assert.match(qml, /media\.videoInputs\.findIndex\(input => String\(input\.id\) === device\)/);
  assert.match(qml, /Loader\s*\{\s*active: root\.deviceIndex >= 0 && !root\.disconnected/);
});

test('preview entry, camera launcher and Hyprland rule agree', () => {
  const entry = readFileSync(new URL('camera-preview.qml', shell), 'utf8');
  const rule = readFileSync(new URL('../compositor/providers/hyprland/defaults.lua', shell), 'utf8');
  const command = readFileSync(new URL('../../system/camera/camera-control', shell), 'utf8');
  const id = /^\/\/@ pragma AppId ([a-z-]+)$/m.exec(entry)?.[1];
  assert.equal(id, 'mirroros-camera-preview');
  assert.ok(rule.includes(`class = "^${id}$"`));
  assert.match(rule, /name = "mirroros-camera-preview"[\s\S]*?size = \{ 640, 420 \}[\s\S]*?pin = true/);
  assert.match(command, /preview_qml=\/usr\/share\/mirroros\/shell\/camera-preview\.qml/);
});
