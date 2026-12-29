// The types of what the box says and takes, from the schemas of contracts/: src/box/contracts.ts. `node scripts/types.mjs --check` fails when it is old.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const TOP = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const OUT = path.join(TOP, 'mobile', 'src', 'box', 'contracts.ts');
const CONTRACTS = { 'box-v1': 'Box', 'bots-v1': 'Bots', 'gateway-v1': 'Gateway', 'voice-v1': 'Voice' };
const camel = (s) => s.replace(/(^|[-_/])([a-z0-9])/g, (_, __, c) => c.toUpperCase());

const lines = ['// Made by scripts/types.mjs from contracts/. Do not edit: change the schema and run it again.', '/* eslint-disable */', ''];
for (const [dir, prefix] of Object.entries(CONTRACTS)) {
  const at = path.join(TOP, 'contracts', dir, 'schemas');
  const files = fs.readdirSync(at).filter((f) => f.endsWith('.schema.json')).sort();
  for (const file of files) {
    const me = prefix + camel(file.replace('.schema.json', ''));
    const schema = JSON.parse(fs.readFileSync(path.join(at, file), 'utf8'));
    const nameOf = (ref) => {
      const [where, inside = ''] = ref.split('#');
      const other = where ? prefix + camel(where.replace('.schema.json', '')) : me;
      if (inside.startsWith('/$defs/')) return other + camel(inside.slice('/$defs/'.length));
      return inside ? other + inside.split('/').filter((p) => p && p !== 'properties').map((p) => `['${p}']`).join('') : other;
    };
    const type = (s) => {
      if (s.$ref) return nameOf(s.$ref);
      if (s.const !== undefined) return JSON.stringify(s.const);
      if (s.enum) return s.enum.map((v) => JSON.stringify(v)).join(' | ');
      const base = s.type === 'object' || s.properties ? object(s) : null;
      const some = s.anyOf || (s.oneOf && s.oneOf.every((o) => o.$ref || o.type || o.properties?.op) ? s.oneOf : null);
      if (some && !(base && s.anyOf)) return some.map((o) => (/[|&]/.test(type(o)) ? `(${type(o)})` : type(o))).join(' | ');
      if (base) return base;
      if (s.type === 'array') return `Array<${type(s.items || {})}>`;
      if (Array.isArray(s.type)) return s.type.map((t) => type({ type: t })).join(' | ');
      return { string: 'string', integer: 'number', number: 'number', boolean: 'boolean', null: 'null' }[s.type] || 'unknown';
    };
    const object = (s) => {
      if (!s.properties) return `Record<string, ${s.additionalProperties && typeof s.additionalProperties === 'object' ? type(s.additionalProperties) : 'any'}>`;
      return `{ ${Object.entries(s.properties).map(([k, v]) => `${/^\w+$/.test(k) ? k : JSON.stringify(k)}${(s.required || []).includes(k) ? '' : '?'}: ${type(v)}`).join('; ')} }`;
    };
    if (!file.startsWith('common')) lines.push(`export type ${me} = ${type(schema)};`);
    for (const [k, v] of Object.entries(schema.$defs || {})) lines.push(`export type ${me}${camel(k)} = ${type(v)};`);
    if (file === 'group-state.schema.json') {
      lines.push(`export interface ${prefix}Groups {`);
      for (const { if: { properties: p }, then } of schema.allOf) lines.push(`  '${p.group.const}${p.view?.const ? `/${p.view.const}` : ''}': ${type(then.properties.state)};`);
      lines.push('}');
    }
  }
  lines.push('');
}
const text = lines.join('\n');
if (process.argv.includes('--check')) {
  if (!fs.existsSync(OUT) || fs.readFileSync(OUT, 'utf8') !== text) { console.error('src/box/contracts.ts is older than contracts/: run node scripts/types.mjs'); process.exit(1); }
} else fs.writeFileSync(OUT, text);
