// Every key of the Terminal Cockpit, in one table: the footer and the help are built from it, docs/herdr-cockpit-design.md lists
// the same, and tests/fast/test_cockpit_words.py feeds each key through cockpit-input.mjs (which handles them) so the two agree.
//
//   prefix: the keys after Ctrl+A ('\x01' is Ctrl+A itself);
//   alt:    the Alt layer (Alt+<key>, any case);
//   seq:    a key the cockpit reads outside both layers (Shift+PgUp/PgDn), with how it is written;
//   label:  the i18n key of its line in the help (cockpit-i18n.mjs), `${label}_short` its word in the footer;
//   footer: its place in the footer when nothing else shows there (the narrowest terminal keeps the first ones).

import { t } from './cockpit-i18n.mjs';

export const KEYS = [
  { id: 'switch', prefix: ['1', '2', '3', '4', '5', '6', '7', '8', '9'], alt: ['1', '2', '3', '4', '5', '6', '7', '8', '9'], label: 'key.switch', footer: 2 },
  { id: 'cycle', prefix: ['n', 'p'], label: 'key.cycle' },
  { id: 'shell', prefix: ['c'], alt: ['n'], label: 'key.shell', footer: 3 },
  { id: 'agent', prefix: ['C'], label: 'key.agent' },
  { id: 'close', prefix: ['x'], label: 'key.close' },
  { id: 'sidebar', prefix: ['b'], alt: ['b'], label: 'key.sidebar', footer: 4 },
  { id: 'sysop', prefix: ['s'], alt: ['s'], label: 'key.sysop', footer: 5 },
  { id: 'goal', prefix: ['g'], alt: ['g'], label: 'key.goal', footer: 6 },
  { id: 'allow', prefix: ['a'], label: 'key.allow' },
  { id: 'veto', prefix: ['v'], label: 'key.veto' },
  { id: 'stop', prefix: ['X'], label: 'key.stop' },
  { id: 'theme', prefix: ['t'], alt: ['t'], label: 'key.theme', footer: 7 },
  { id: 'literal', prefix: ['\x01'], label: 'key.literal' },
  { id: 'help', prefix: ['?'], label: 'key.help', footer: 1 },
  { id: 'detach', prefix: ['d', 'q'], label: 'key.detach', footer: 8 },
  { id: 'scroll', seq: ['\x1b[5;2~', '\x1b[6;2~'], seqText: 'Shift+PgUp / PgDn', label: 'key.scroll' },
];

export function keyById(id) {
  return KEYS.find((k) => k.id === id) || null;
}

function keyName(k) {
  return k === '\x01' ? 'Ctrl+A' : k;
}

// '1-9' for a run of digits, 'n/p' for a few keys.
function keyList(keys, sep = '/') {
  if (keys.length === 9 && keys[0] === '1' && keys[8] === '9') return '1-9';
  return keys.map(keyName).join(sep);
}

// The binding as the help writes it: "Ctrl+A b / Alt+B".
export function longChord(entry) {
  const parts = [];
  if (entry.prefix) parts.push(`Ctrl+A ${keyList(entry.prefix, ' / ')}`);
  if (entry.alt) parts.push(`Alt+${keyList(entry.alt).toUpperCase()}`);
  if (entry.seqText) parts.push(entry.seqText);
  return parts.join(' / ');
}

// The binding as the footer writes it: the Alt key when there is one (one key press), else "^A d".
export function shortChord(entry, preferPrefix = false) {
  if (entry.alt && !preferPrefix) return `Alt+${keyList(entry.alt).toUpperCase()}`;
  if (entry.prefix) return `^A ${keyList(entry.prefix)}`;
  return entry.seqText || '';
}

// [chord, label] for each line of the help, in the table's order.
export function helpEntries() {
  return KEYS.map((k) => [longChord(k), t(k.label)]);
}

// [chord, word] for the footer when nothing else shows there: the prefix first, then the entries marked `footer`.
export function footerHints() {
  const out = [['^A', ` ${t('foot.prefix')}`]];
  for (const k of KEYS.filter((x) => x.footer).sort((a, b) => a.footer - b.footer)) {
    out.push([shortChord(k), ` ${t(`${k.label}_short`)}`]);
  }
  return out;
}

// [key, word] for the footer while Ctrl+A waits for its second key: every prefix binding.
export function prefixHints() {
  return KEYS.filter((k) => k.prefix).map((k) => [keyList(k.prefix), ` ${t(`${k.label}_short`)}`]);
}
