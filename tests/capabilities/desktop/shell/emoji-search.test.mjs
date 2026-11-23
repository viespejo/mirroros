// Emoji picker contracts: the pinned bundled catalog, the unchanged search module and the copy-only picker source.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const search = require('../../../../capabilities/desktop/shell/emoji/EmojiSearch.js');
const merge = require('../../../../capabilities/desktop/shell/emoji/EmojiCatalog.js');
const shell = new URL('../../../../capabilities/desktop/shell/', import.meta.url);
const read = file => readFileSync(new URL(file, shell), 'utf8');
const raw = read('emoji/emojis.json');
const catalog = search.parseEmojis(raw);
const picker = read('emoji/EmojiPicker.qml');
const entrypoint = read('shell.qml');
const all = query => search.filterEmojis(catalog, query, catalog.length);
const spanishRaw = read('emoji/emojis-es.json');
const spanish = merge.parseKeywords(spanishRaw);
const merged = merge.withKeywords(catalog, spanish);
const find = query => search.filterEmojis(merged, merge.fold(query), merged.length);
const points = text => [...text].map(char => char.codePointAt(0).toString(16));

test('the bundled catalog is the pinned Omarchy copy with 1870 English entries', () => {
  // Omarchy 2eb7eb320a4eb03a721cbaf3fb3af1bc726404d6 shell/plugins/emojis/emojis.json, byte for byte.
  assert.equal(createHash('sha256').update(readFileSync(new URL('emoji/emojis.json', shell))).digest('hex'),
    '48c9e885e2c1b948170d0508e34433fb5d15ad1946d171a12f746005c6f8664f');
  assert.equal(catalog.length, 1870);
  for (const entry of catalog) {
    assert.equal(typeof entry.e, 'string');
    assert.ok(entry.e.length > 0);
    assert.equal(typeof entry.k, 'string');
  }
  assert.equal(all('').length, catalog.length);
});

test('search matches keyword substrings case-insensitively', () => {
  const lower = all('grinning');
  assert.ok(lower.length > 0);
  assert.deepEqual(all('GRINNING'), lower);
  assert.deepEqual(all('  GrInNiNg  '), lower);
  assert.ok(all('grin').map(entry => entry.e).includes('\u{1F600}'));
  assert.equal(all('THUMBS UP')[0].e, '\u{1F44D}');
});

test('a query without matches returns no results', () => {
  assert.deepEqual(all('zzzz-no-such-emoji'), []);
  assert.deepEqual(search.filterEmojis([], 'smile', 0), []);
  assert.deepEqual(search.parseEmojis('not json'), []);
});

test('results keep the exact Unicode sequence of the catalog', () => {
  const first = query => all(query)[0].e;
  assert.deepEqual(points(first('rainbow flag')), ['1f3f3', 'fe0f', '200d', '1f308']);
  assert.deepEqual(points(first('flag: spain')), ['1f1ea', '1f1f8']);
  assert.deepEqual(points(first('woman technologist')), ['1f469', '200d', '1f4bb']);
  assert.deepEqual(points(first('keycap: 1')), ['31', 'fe0f', '20e3']);
  const byKeywords = new Map(catalog.map(entry => [entry.k, entry.e]));
  for (const entry of all('family')) assert.equal(entry.e, byKeywords.get(entry.k));
});

test('the bundled Spanish keywords are the pinned CLDR 49 build for every catalog sequence', () => {
  // node tests/capabilities/desktop/shell/emoji-es-catalog.mjs <cldr release-49 checkout> --check
  assert.equal(createHash('sha256').update(readFileSync(new URL('emoji/emojis-es.json', shell))).digest('hex'),
    '2d3d92aeeb1aa8fb5cc314d2ed38bd7b127887a85e9fb1fdaaeb07d2b200c445');
  assert.deepEqual(spanish.map(entry => entry.e), catalog.map(entry => entry.e));
  for (const entry of spanish) assert.ok(entry.k.length > 0);
});

test('Spanish keywords are appended to the English ones and searches ignore case and accents', () => {
  assert.equal(merge.fold('Corazón ESPAÑA Pingüino'), 'corazon espana pinguino');
  assert.deepEqual(merged.map(entry => entry.e), catalog.map(entry => entry.e));
  const heart = merged.find(entry => entry.e === '\u2764\uFE0F');
  assert.ok(heart.k.startsWith(merge.fold(catalog.find(entry => entry.e === '\u2764\uFE0F').k) + ' '));
  assert.match(heart.k, /corazon rojo/);
  assert.deepEqual(find('corazon'), find('CORAZÓN'));
  assert.ok(find('corazón').map(entry => entry.e).includes('\u2764\uFE0F'));
  assert.ok(find('españa').map(entry => entry.e).includes('\u{1F1EA}\u{1F1F8}'));
  assert.ok(find('gato').length > 0);
  assert.deepEqual(find('thumbs up').map(entry => entry.e), all('thumbs up').map(entry => entry.e));
  assert.deepEqual(find('zzzz-no-such-emoji'), []);
  assert.deepEqual(merge.withKeywords(catalog.slice(0, 2), merge.parseKeywords('not json')).map(entry => entry.k),
    catalog.slice(0, 2).map(entry => merge.fold(entry.k)));
});

test('the Spanish keyword generator matches CLDR sequences without U+FE0F and checks without writing', () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), 'mirroros-emoji-es-'));
  try {
    const shellDir = path.join(tmp, 'shell');
    const cldr = path.join(tmp, 'cldr');
    mkdirSync(path.join(shellDir, 'emoji'), { recursive: true });
    for (const dir of ['annotations', 'annotationsDerived']) mkdirSync(path.join(cldr, 'common', dir), { recursive: true });
    writeFileSync(path.join(shellDir, 'emoji/emojis.json'), JSON.stringify([
      { e: '\u2764\uFE0F', k: 'red heart' }, { e: 'X', k: 'none' }, { e: '\u{1F1EA}\u{1F1F8}', k: 'spain' }]));
    writeFileSync(path.join(cldr, 'common/annotations/es.xml'),
      '<annotation cp="\u2764">corazón | Emoción | rojo</annotation>\n<annotation cp="\u2764" type="tts">corazón rojo</annotation>\n');
    writeFileSync(path.join(cldr, 'common/annotationsDerived/es.xml'),
      '<annotation cp="\u{1F1EA}\u{1F1F8}">Bandera &amp; país</annotation>\n<annotation cp="\u{1F1EA}\u{1F1F8}" type="tts">Bandera: España</annotation>\n');
    const script = fileURLToPath(new URL('emoji-es-catalog.mjs', import.meta.url));
    const run = (...args) => spawnSync(process.execPath, [script, ...args],
      { encoding: 'utf8', env: { ...process.env, MIRROROS_SHELL_DIR: shellDir } });
    assert.equal(run(cldr, '--check').status, 1);
    assert.equal(run(cldr).status, 0);
    assert.equal(readFileSync(path.join(shellDir, 'emoji/emojis-es.json'), 'utf8'),
      '[\n{"e":"\u2764\uFE0F","k":"corazón rojo emoción"},\n{"e":"\u{1F1EA}\u{1F1F8}","k":"bandera: españa bandera & país"}\n]\n');
    assert.equal(run(cldr, '--check').status, 0);
    assert.equal(run().status, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test('the picker copies the selected sequence with wl-copy only and never pastes or types', () => {
  assert.match(picker, /copyProcess\.command = \["wl-copy", "--type", "text\/plain", "--", root\.activeRow\.e\]/);
  assert.doesNotMatch(picker.replace(/^\s*\/\/.*$/gm, ''), /wtype|ydotool|execDetached|insert|sendShortcut|--sensitive/);
  assert.match(picker, /if \(root\.copying \|\| !root\.activeRow\) return/);
  assert.match(picker, /if \(code === 0\) root\.close\(\)/);
  assert.match(picker, /path: Quickshell\.shellPath\("emoji\/emojis\.json"\)/);
  assert.match(picker, /EmojiSearch\.filterEmojis\(root\.emojis, EmojiCatalog\.fold\(root\.filterText\), root\.emojis\.length\)/);
  assert.match(picker, /EmojiCatalog\.withKeywords\(root\.englishEmojis, root\.spanishKeywords\)/);
  assert.match(picker, /path: Quickshell\.shellPath\("emoji\/emojis-es\.json"\)/);
  assert.match(picker, /emojiFamily: "Noto Color Emoji"/);
});

test('the picker opens focused on search and Escape closes without copying', () => {
  assert.match(picker, /Qt\.callLater\(function\(\) \{ filterInput\.forceActiveFocus\(\) \}\)/);
  assert.match(picker, /keyHandler: keyCatcher/);
  const escape = picker.slice(picker.indexOf('Qt.Key_Escape'), picker.indexOf('Qt.Key_Left'));
  assert.match(escape, /root\.setFilter\(""\)/);
  assert.match(escape, /root\.close\(\)/);
  assert.doesNotMatch(escape, /activate/);
  assert.match(picker, /if \(!root\.rows\.length\) root\.selectedIndex = -1/);
});

test('the shell composes the picker and exposes the emoji IPC target', () => {
  assert.match(entrypoint, /^import "emoji"$/m);
  assert.match(entrypoint, /property EmojiPicker emojiPicker: EmojiPicker \{ \}/);
  const ipc = entrypoint.slice(entrypoint.indexOf('target: "emoji"'));
  assert.match(ipc, /function open\(\): string \{\n\s+desktopShell\.emojiPicker\.open\(\)/);
  assert.match(ipc, /function toggle\(\): string \{\n\s+desktopShell\.emojiPicker\.toggle\(\)/);
});
