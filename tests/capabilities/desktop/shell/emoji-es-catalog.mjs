#!/usr/bin/env node
// Build/check the bundled Spanish emoji keywords from Unicode CLDR annotations (Unicode-3.0).
// Reads common/annotations/es.xml and common/annotationsDerived/es.xml from a CLDR checkout, matches them to the
// sequences of the unchanged English catalog ignoring U+FE0F (CLDR omits it), and writes emoji/emojis-es.json:
// one {"e","k"} entry per line in catalog order, keywords lowercased with the text-to-speech name first and repeated
// words removed. Entries without a Spanish annotation are omitted.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = process.env.MIRROROS_SHELL_DIR
  || path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../../../capabilities/desktop/shell');
const catalogPath = path.join(root, 'emoji/emojis.json');
const outputPath = path.join(root, 'emoji/emojis-es.json');
const usage = 'Usage: node tests/capabilities/desktop/shell/emoji-es-catalog.mjs <cldr-checkout> [--check]';
const args = process.argv.slice(2);
const flags = args.filter(arg => arg.startsWith('--'));
const sources = args.filter(arg => !arg.startsWith('--'));
if (sources.length !== 1 || flags.some(flag => flag !== '--check')) {
  console.error(usage);
  process.exit(2);
}

const entities = { '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&apos;': "'" };
const decode = text => text.replace(/&(amp|lt|gt|quot|apos);/g, entity => entities[entity]);
const bare = sequence => sequence.replace(/\uFE0F/g, '');
const names = new Map();
const keywords = new Map();
for (const file of ['common/annotations/es.xml', 'common/annotationsDerived/es.xml']) {
  const xml = fs.readFileSync(path.join(sources[0], file), 'utf8');
  for (const match of xml.matchAll(/<annotation cp="([^"]+)"( type="tts")?>([^<]*)<\/annotation>/g)) {
    const sequence = bare(decode(match[1]));
    const text = decode(match[3]).trim();
    if (!text) continue;
    if (match[2]) names.set(sequence, text);
    else keywords.set(sequence, text.split('|').map(value => value.trim()).filter(Boolean));
  }
}

const catalog = JSON.parse(fs.readFileSync(catalogPath, 'utf8'));
if (!Array.isArray(catalog)) throw new Error('The English catalog must be a JSON array');
const lines = [];
for (const entry of catalog) {
  const sequence = bare(entry.e);
  const phrases = [names.get(sequence), ...(keywords.get(sequence) || [])].filter(Boolean);
  const words = [...new Set(phrases.flatMap(phrase => phrase.toLowerCase().split(/\s+/)).filter(Boolean))];
  if (words.length) lines.push(JSON.stringify({ e: entry.e, k: words.join(' ') }));
}
const text = '[\n' + lines.join(',\n') + '\n]\n';
console.error(`Spanish keywords for ${lines.length} of ${catalog.length} catalog entries`);
if (flags.includes('--check')) {
  if (!fs.existsSync(outputPath) || fs.readFileSync(outputPath, 'utf8') !== text) {
    console.error(`${outputPath} is out of date`);
    process.exit(1);
  }
} else {
  fs.writeFileSync(outputPath, text);
}
