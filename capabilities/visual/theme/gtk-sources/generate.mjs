#!/usr/bin/env node
// Development-time generator. Configure publishes the committed palettes; it never runs this.
// Usage: node capabilities/visual/theme/gtk-sources/generate.mjs <theme>
import { lstatSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const themes = realpathSync(join(here, '..'));
const tokens = JSON.parse(readFileSync(join(here, 'token-roles.json'), 'utf8'));
const neutrals = { white: '#ffffff', black: '#000000' };

const semantic = {
  accent: 'accent', background: 'background', surface: 'dark_background', deep: 'darker_background',
  raised: 'lighter_background', selection: 'selection', border: 'muted', foreground: 'foreground',
  text: 'light_foreground', bright: 'bright_foreground', secondary: 'dark_foreground',
  dim: { mix: ['background', 'foreground'], ratio: 0.62 }, error: 'red', warning: 'bright_yellow', success: 'green',
};

const gtk4Aliases = {
  theme_bg_color: 'background', theme_fg_color: 'foreground', theme_base_color: 'surface', theme_text_color: 'text',
  theme_selected_bg_color: 'selection', theme_selected_fg_color: 'bright', insensitive_bg_color: 'background',
  insensitive_fg_color: 'border', borders: 'selection', warning_color: 'warning', error_color: 'error',
  success_color: 'success', accent_bg_color: 'accent', accent_fg_color: 'deep', accent_color: 'secondary',
};

function channels(hex) {
  return [1, 3, 5].map(offset => parseInt(hex.slice(offset, offset + 2), 16));
}

function color(roles, role) {
  const value = Object.hasOwn(neutrals, role) ? neutrals[role] : roles[role];
  if (!value) throw new Error(`palette has no ${role}`);
  return value;
}

function format(roles, expression) {
  if (typeof expression === 'string' && Object.hasOwn(neutrals, expression)) return expression;
  if (expression.mix) {
    const [a, b] = expression.mix.map(role => channels(color(roles, role)));
    // Ratios are integer percentages; round each interpolated sRGB channel half up.
    const weight = Math.round(expression.ratio * 100);
    return '#' + a.map((v, i) => Math.round(((100 - weight) * v + weight * b[i]) / 100)
      .toString(16).padStart(2, '0')).join('');
  }
  const value = color(roles, expression.role);
  if (Object.hasOwn(expression, 'alpha')) return `rgba(${channels(value).join(', ')}, ${expression.alpha})`;
  return value;
}

const define = (name, value) => `@define-color ${name} ${value};`;

export function generatePalettes(text) {
  const roles = Object.assign(Object.create(null), Object.fromEntries([...text
    .matchAll(/^([a-z_]+)[ \t]*=[ \t]*"(#[a-fA-F0-9]{6})"[ \t]*(?:#[^\r\n]*)?\r?$/gm)]
    .map(([, key, value]) => [key, value.toLowerCase()])));
  const aliases = Object.entries(semantic).map(([name, expression]) => define(`mirroros_${name}`,
    format(roles, typeof expression === 'string' ? { role: expression } : expression)));
  return Object.fromEntries(Object.entries(tokens).map(([file, entries]) => [file, [
    '/* Generated from colors.toml by gtk-sources/generate.mjs; see ../sources.md. */',
    ...aliases,
    ...(file === 'gtk-4.0.css' ? ['', ...Object.entries(gtk4Aliases)
      .map(([name, role]) => define(name, `@mirroros_${role}`))] : []),
    '',
    ...Object.entries(entries).map(([name, expression]) => define(name, format(roles, expression))),
    '',
  ].join('\n')]));
}

function main(args) {
  const [slug] = args;
  if (args.length !== 1 || !/^[a-z0-9][a-z0-9-]*$/.test(slug) || slug === 'default') {
    throw new Error('expected a non-default theme slug; default GTK palettes retain their upstream literals');
  }
  const directory = join(themes, slug);
  if (realpathSync(directory) !== directory) throw new Error(`expected a direct theme directory: ${slug}`);
  const palettes = Object.entries(generatePalettes(readFileSync(join(directory, 'colors.toml'), 'utf8')));
  for (const [file] of palettes) {
    const existing = lstatSync(join(directory, file), { throwIfNoEntry: false });
    if (existing && (!existing.isFile() || existing.nlink !== 1)) throw new Error(`unsafe destination: ${file}`);
  }
  for (const [file, css] of palettes) writeFileSync(join(directory, file), css);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(`generate GTK palettes: ${error.message}`);
    process.exitCode = 1;
  }
}
