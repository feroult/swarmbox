// The words of JSON Schema that the contracts use (container/api/schema.mjs): for each, what it takes, what it refuses, and which mistake it names.
// Run with: node --test tests/fast/test_api_schema.mjs
import test from 'node:test';
import { checker } from '../../container/api/schema.mjs';
import { assert, fs, path, tempDir } from '../support/api/kit.mjs';

/** A checker of these schemas, by name. */
function schemas(t, all) {
  const dir = tempDir(t);
  for (const [name, s] of Object.entries(all)) fs.writeFileSync(path.join(dir, `${name}.schema.json`), JSON.stringify(s));
  return checker(dir);
}

test('each word takes what it says and refuses the rest; one about another kind of value says nothing', (t) => {
  const rows = [
    [{ type: 'object' }, [{}], [null, [], 'x']], [{ type: ['string', 'null'] }, ['', null], [1, {}]], [{ type: 'integer' }, [0, -1], [1.5, '1']], [{ type: 'number' }, [1.5], ['1', null]],
    [{ type: 'boolean' }, [false], [0, null]], [{ type: 'array' }, [[]], [{}]], [{ const: { a: 1 } }, [{ a: 1 }], [{ a: 2 }, 1]], [{ enum: ['a', null] }, ['a', null], ['b', '']],
    [{ pattern: '^a' }, ['ab', 1], ['b']], [{ minLength: 2 }, ['ab', 1, '\u{1F600}b'], ['a', '\u{1F600}']], [{ maxLength: 2 }, ['ab', '\u{1F600}\u{1F600}', 123], ['abc', '\u{1F600}\u{1F600}\u{1F600}']],
    [{ minimum: 1 }, [1, 2, 'a'], [0]], [{ maximum: 3 }, [3, 2, 'a'], [4]], [{ minItems: 1 }, [[1], {}], [[]]], [{ maxItems: 1 }, [[], [1], 'abc'], [[1, 2]]],
    [{ uniqueItems: true }, [[1, 2], [], 'aa'], [[{ a: 1 }, 2, { a: 1 }]]], [{ uniqueItems: false }, [[1, 1]], []], [{ minProperties: 1 }, [{ a: 1 }, 'x', []], [{}]],
    [{ required: ['a', 'b'] }, [{ a: null, b: 1 }, 'x', null], [{ a: 1 }, { toString: 1 }]], [{ properties: { a: { type: 'null' } } }, [{ a: null }, {}, 'x'], [{ a: 1 }]],
    [{ properties: { a: {} }, additionalProperties: false }, [{ a: 1 }, 'x'], [{ a: 1, b: 1 }, { toString: 1 }]], [{ additionalProperties: true }, [{ a: 1 }], []], [{ additionalProperties: { type: 'null' } }, [{ a: null }], [{ a: 1 }]],
    [{ propertyNames: { pattern: '^a' } }, [{ ab: 1 }, 'b'], [{ ab: 1, b: 1 }]], [{ items: { type: 'null' } }, [[null], [], 'x'], [[null, 1]]],
    [{ allOf: [{ minimum: 1 }, { maximum: 3 }] }, [2], [0, 4]], [{ anyOf: [{ const: 1 }, { const: 2 }] }, [1, 2], [3]], [{ oneOf: [{ minimum: 1 }, { maximum: 3 }] }, [0, 4], [2]],
    [{ not: { const: 1 } }, [2], [1]], [{ if: { required: ['a'] }, then: { required: ['b'] }, else: { required: ['c'] } }, [{ a: 1, b: 1 }, { c: 1 }], [{ a: 1, c: 1 }, { b: 1 }]],
    [{ if: { required: ['a'] }, then: { required: ['b'] } }, [{}], [{ a: 1 }]], [{ title: 'x', description: 'y', format: 'date-time' }, ['no date', 1], []],
  ];
  const check = schemas(t, Object.fromEntries(rows.map(([s], i) => [`s${i}`, s])));
  rows.forEach(([s, good, bad], i) => {
    for (const v of good) assert.equal(check(`s${i}`, v), '', `${JSON.stringify(s)} takes ${JSON.stringify(v)}`);
    for (const v of bad) assert.notEqual(check(`s${i}`, v), '', `${JSON.stringify(s)} refuses ${JSON.stringify(v)}`);
  });
});

test('a mistake is named by where it is, also in a part that another schema describes', (t) => {
  const check = schemas(t, {
    ask: { $defs: { size: { minimum: 1 } }, properties: { size: { $ref: '#/$defs/size' }, by: { $ref: 'who.schema.json#/$defs/name' }, all: { items: { $ref: 'who.schema.json' } } } },
    who: { $defs: { name: { type: 'string' } }, properties: { name: { $ref: '#/$defs/name' } } },
    lost: { $ref: '#/$defs/none' },
  });
  assert.equal(check('ask', { size: 1, by: 'me', all: [{ name: 'x' }] }), '');
  assert.deepEqual([{ size: 0 }, { by: 1 }, { all: [{ name: 'x' }, { name: 1 }] }].map((v) => check('ask', v).split(' ')[0]), ['ask.size', 'ask.by', 'ask.all[1].name']);
  assert.throws(() => check('lost', 1), /no #\/\$defs\/none/);
});

test('of several shapes, the one whose constants fit says what is wrong', (t) => {
  const kind = (k, more) => ({ properties: { kind: { const: k }, ...more } });
  const check = schemas(t, { x: { oneOf: [kind('a', { n: { type: 'integer' } }), kind('b', { n: { type: 'string' } })] } });
  assert.equal(check('x', { kind: 'b', n: 'yes' }), '');
  assert.match(check('x', { kind: 'b', n: 1 }), /x\.n is not string/);
  assert.match(check('x', { kind: 'c', n: 1 }), /x\.kind is not "a"/);
});
