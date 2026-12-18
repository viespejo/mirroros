import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { generatePalettes } from '../../../../capabilities/visual/theme/gtk-sources/generate.mjs';

const visual = new URL('../../../../capabilities/visual/', import.meta.url);
const read = path => readFileSync(new URL(path, visual), 'utf8');
const sha256 = data => createHash('sha256').update(data).digest('hex');
const defaults = read('theme/default/colors.toml');
const table = JSON.parse(read('theme/gtk-sources/token-roles.json'));
const cases = [
  { version: 4, count: 114, pattern: /mirroros_osaka_\d+/, overrides: ['057', '060', '061'],
    literalHash: '392c4fa840118cb0af38f559383677ffc8da73a9688d13cd56edceab839382ca',
    upstreamHash: 'b6496357400b151588e63aab6048d5b998083aa7a6cf9db60b26ce83f1d52596' },
  { version: 3, count: 211, pattern: /mirroros_osaka_gtk3_\d+/, overrides: ['069', '072', '073'],
    literalHash: '4e2e0b15ac349be96ea1fa0b1043ae2b0f221810cb8a98a1dfcaba974576dc4d',
    upstreamHash: '44a62ba35af01c67ae163fe400e882dac001efc165e3ae84b075416b0dd7ea5a' },
];

function definitions(css, pattern) {
  return [...css.matchAll(new RegExp(`^@define-color (${pattern.source}) ([^;]+);$`, 'gm'))]
    .map(([, name, value]) => [name, value]);
}

function rgba(value) {
  if (value === 'white') return [255, 255, 255, 1];
  if (value === 'black') return [0, 0, 0, 1];
  if (value.startsWith('rgba(')) return value.slice(5, -1).split(',').map(Number);
  assert.match(value, /^#(?:[\da-f]{3}|[\da-f]{6})$/i);
  const hex = value.length === 4 ? value.slice(1).replace(/./g, '$&$&') : value.slice(1);
  return [...hex.matchAll(/../g)].map(([pair]) => parseInt(pair, 16)).concat(1);
}

for (const { version, count, pattern, overrides, literalHash, upstreamHash } of cases) {
  const file = `gtk-${version}.0.css`;
  test(`GTK${version} generates every token in first-use order within the Osaka tolerance`, () => {
    const literals = definitions(read(`theme/default/${file}`), pattern);
    const css = generatePalettes(defaults)[file];
    const generated = definitions(css, pattern);
    assert.equal(literals.length, count);
    assert.deepEqual(Object.keys(table[file]), literals.map(([token]) => token));
    assert.deepEqual(generated.map(([token]) => token), Object.keys(table[file]));
    assert.match(css, /^\/\* Generated from colors.toml/);
    assert.match(css, /@define-color mirroros_dim #7e8467;/);
    assert.ok(css.indexOf('@define-color mirroros_accent ') < css.indexOf(`@define-color ${literals[0][0]} `));

    for (const [i, [token, literal]] of literals.entries()) {
      const expected = rgba(literal);
      const actual = rgba(generated[i][1]);
      const destructive = overrides.includes(token.slice(-3));
      const tolerance = destructive ? 102 : 61;
      if (destructive) assert.deepEqual(table[file][token], { role: 'red', alpha: expected[3] });
      for (let channel = 0; channel < 3; channel++) {
        const difference = Math.abs(expected[channel] - actual[channel]);
        assert.ok(difference <= tolerance, `${token} channel ${channel}: ${difference} > ${tolerance}`);
      }
      assert.equal(actual[3], expected[3], `${token} alpha`);
    }
  });

  test(`GTK${version} default literals and the pinned upstream reconstruction stay byte-identical`, () => {
    const literalCss = read(`theme/default/${file}`);
    assert.equal(sha256(literalCss), literalHash);
    const literals = new Map(definitions(literalCss, pattern));
    const reconstructed = read(`gtk${version}/base.css`).replace(/^\/\* Adapted[\s\S]*?\*\/\n/, '')
      .replace(new RegExp(`@(${pattern.source})`, 'g'), (_, token) => {
        assert.ok(literals.has(token), token);
        return literals.get(token);
      });
    assert.equal(sha256(reconstructed), upstreamHash);
  });
}

test('generation is deterministic and uses the input palette rather than Osaka literals', () => {
  const other = defaults.replace('accent = "#509475"', 'accent = "#123456"');
  const generated = generatePalettes(other);
  assert.deepEqual(generated, generatePalettes(other));
  for (const css of Object.values(generated)) assert.match(css, /@define-color mirroros_accent #123456;/);
  assert.match(generated['gtk-4.0.css'], /@define-color mirroros_osaka_008 rgba\(18, 52, 86, 0\.8\);/);
  assert.match(generated['gtk-3.0.css'], /@define-color mirroros_osaka_gtk3_002 #123456;/);
  assert.throws(() => generatePalettes(other.replace(/^accent = .*$/m, '')), /palette has no accent/);
});

test('the CLI refuses to regenerate the literal default palettes', () => {
  const generator = fileURLToPath(new URL('theme/gtk-sources/generate.mjs', visual));
  const result = spawnSync(process.execPath, [generator, 'default'], { encoding: 'utf8' });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /default GTK palettes retain their upstream literals/);
});
