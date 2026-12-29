// The requests of box-v1 checked with the schemas of the contract itself (contract/, copies of contracts/box-v1/schemas that a test compares).
// Only the words of JSON Schema those files use; one it does not know is an error at the start, never a check that is skipped.
import fs from 'node:fs';
import path from 'node:path';

const PLAIN = new Set(['$schema', '$id', '$defs', 'title', 'description', 'format']);
const TYPES = {
  object: (v) => v !== null && typeof v === 'object' && !Array.isArray(v), array: Array.isArray, string: (v) => typeof v === 'string',
  boolean: (v) => typeof v === 'boolean', null: (v) => v === null, integer: Number.isInteger, number: (v) => typeof v === 'number',
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const long = (s) => [...s].length;

export function checker(dir) {
  const files = new Map(fs.readdirSync(dir).filter((f) => f.endsWith('.schema.json')).map((f) => [f, JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'))]));
  const patterns = new Map();
  const pattern = (p) => { if (!patterns.has(p)) patterns.set(p, new RegExp(p, 'u')); return patterns.get(p); };

  function find(ref, file) {
    const [name, where] = ref.split('#');
    let s = files.get(name || file);
    for (const k of (where || '').split('/').filter(Boolean)) s = s && s[k];
    if (!s) throw new Error(`${file}: no ${ref}`);
    return [s, name || file];
  }

  // The first thing that is wrong, or ''.
  function wrong(v, s, file, at) {
    for (const [word, rule] of Object.entries(s)) {
      const w = PLAIN.has(word) ? '' : RULES[word] ? RULES[word](v, rule, file, at, s) : null;
      if (w === null) throw new Error(`${file}: the word ${word} is not known`);
      if (w) return w;
    }
    return '';
  }
  const isObject = TYPES.object;
  const RULES = {
    $ref: (v, r, file, at) => { const [s, f] = find(r, file); return wrong(v, s, f, at); },
    type: (v, t, _, at) => ([].concat(t).some((x) => TYPES[x](v)) ? '' : `${at} is not ${[].concat(t).join(' or ')}`),
    const: (v, c, _, at) => (same(v, c) ? '' : `${at} is not ${JSON.stringify(c)}`),
    enum: (v, l, _, at) => (l.some((x) => same(v, x)) ? '' : `${at} is none of ${l.join(', ')}`),
    pattern: (v, p, _, at) => (typeof v !== 'string' || pattern(p).test(v) ? '' : `${at} has the wrong form`),
    minLength: (v, n, _, at) => (typeof v !== 'string' || long(v) >= n ? '' : `${at} is too short`),
    maxLength: (v, n, _, at) => (typeof v !== 'string' || v.length <= n || long(v) <= n ? '' : `${at} is too long`),
    minimum: (v, n, _, at) => (typeof v !== 'number' || v >= n ? '' : `${at} is under ${n}`),
    maximum: (v, n, _, at) => (typeof v !== 'number' || v <= n ? '' : `${at} is over ${n}`),
    minItems: (v, n, _, at) => (!Array.isArray(v) || v.length >= n ? '' : `${at} has too few`),
    maxItems: (v, n, _, at) => (!Array.isArray(v) || v.length <= n ? '' : `${at} has too many`),
    uniqueItems: (v, on, _, at) => (!on || !Array.isArray(v) || new Set(v.map((x) => JSON.stringify(x))).size === v.length ? '' : `${at} says one twice`),
    minProperties: (v, n, _, at) => (!isObject(v) || Object.keys(v).length >= n ? '' : `${at} says too little`),
    required: (v, l, _, at) => { const k = isObject(v) && l.find((x) => !Object.hasOwn(v, x)); return k ? `${at}.${k} is missing` : ''; },
    properties: (v, p, file, at) => { if (isObject(v)) for (const k of Object.keys(p)) if (Object.hasOwn(v, k)) { const w = wrong(v[k], p[k], file, `${at}.${k}`); if (w) return w; } return ''; },
    additionalProperties: (v, rule, file, at, s) => {
      if (isObject(v)) for (const k of Object.keys(v)) if (!Object.hasOwn(s.properties || {}, k)) { const w = rule === false ? `${at}.${k} is not known` : rule === true ? '' : wrong(v[k], rule, file, `${at}.${k}`); if (w) return w; }
      return '';
    },
    propertyNames: (v, rule, file, at) => { if (isObject(v)) for (const k of Object.keys(v)) { const w = wrong(k, rule, file, `the name ${at}.${k}`); if (w) return w; } return ''; },
    items: (v, rule, file, at) => { if (Array.isArray(v)) for (const [i, x] of v.entries()) { const w = wrong(x, rule, file, `${at}[${i}]`); if (w) return w; } return ''; },
    allOf: (v, l, file, at) => { for (const s of l) { const w = wrong(v, s, file, at); if (w) return w; } return ''; },
    anyOf: (v, l, file, at) => { const w = l.map((s) => wrong(v, s, file, at)); return w.includes('') ? '' : w[0]; },
    oneOf: (v, l, file, at) => {
      const w = l.map((s) => wrong(v, s, file, at));
      const n = w.filter((x) => !x).length;
      // the one it means to be says why: the branch whose constants fit
      return n === 1 ? '' : n ? `${at} says two things at once` : w.find((x) => !/ is not "/.test(x)) || w[0];
    },
    not: (v, s, file, at) => (wrong(v, s, file, at) ? '' : `${at} says what it may not`),
    if: (v, s, file, at, all) => { const branch = wrong(v, s, file, at) ? all.else : all.then; return branch ? wrong(v, branch, file, at) : ''; },
    then: () => '',
    else: () => '',
  };

  /** What is wrong with `v` as `name` of the contract, or ''. */
  return (name, v) => { const file = `${name}.schema.json`; return wrong(v, files.get(file), file, name); };
}
