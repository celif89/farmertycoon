// Wzorcowe wyniki funkcji JavaScriptu, które GDScript musi odtworzyć 1:1 (godot/tests/test_js.gd).
//   node scripts/parity/fixtures.js  → godot/tests/fixtures/js_semantics.json
import { writeFileSync, mkdirSync } from 'node:fs';
import { canon, hashOf } from './canon.js';
import { random, seedToUint32 } from '../../src/sim/rng.js';

let seed = 12345;
const r = () => {
  seed = (seed * 16807) % 2147483647;
  return seed / 2147483647;
};
const nums = [0, 1, -1, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 0.125, 0.375, 1.005, 12.25, 0.1 + 0.2, 1e-7, 123456.789, 1e21, -0.0001, 3.14159, 99.995, 2 / 3];
for (let i = 0; i < 300; i++) nums.push(Math.round((r() - 0.5) * 10 ** (r() * 7 - 2) * 1e6) / 1e6, (r() - 0.5) * 10 ** (r() * 8 - 3));
const out = {
  round: nums.map((x) => [x, Math.round(x)]),
  str: nums.map((x) => [x, String(x)]),
  toFixed: nums.flatMap((x) => [0, 1, 2].map((d) => [x, d, x.toFixed(d)])),
  hypot: Array.from({ length: 300 }, () => {
    const x = (r() - 0.5) * 10 ** (r() * 5 - 1);
    const y = (r() - 0.5) * 10 ** (r() * 5 - 1);
    return [x, y, Math.hypot(x, y)];
  }),
  atan2: Array.from({ length: 400 }, (_, i) => {
    const x = i % 50 === 0 ? 0 : (r() - 0.5) * 10 ** (r() * 5 - 1);
    const y = i % 70 === 0 ? 0 : (r() - 0.5) * 10 ** (r() * 5 - 1);
    return [y, x, Math.atan2(y, x)];
  }),
  rng: (() => {
    const st = { rng: seedToUint32(42) };
    const xs = [];
    for (let i = 0; i < 200; i++) xs.push(random(st));
    return { seed: 42, values: xs, final: st.rng };
  })(),
  seeds: [7, 0, 4294967295, 4294967296.7, -3, 'kokoszkowo', 'Wieś-ŻÓŁW', '', 123.9].map((s) => [s, seedToUint32(s)]),
  canon: (() => {
    const sample = { b: [1, 2.5, null, 'x"y\\z'], a: { '10': 1, '2': -0.0000004, z: null, ą: true }, n: 1e13, t: 'zażółć\n' };
    return { value: sample, canon: canon(sample), hash: hashOf(sample) };
  })(),
  // dokładny odczyt liczb: tekst z JS → bity liczby double (Godot: J.parse_number)
  parse: Array.from({ length: 2000 }, (_, i) => {
    const x = i % 3 === 0 ? r() : (r() - 0.5) * 10 ** (r() * 40 - 20);
    const b = Buffer.alloc(8);
    b.writeDoubleLE(x);
    return [String(x), b.readBigInt64LE().toString()];
  }),
  stringify: (() => {
    const v = { b: [1, 2.5, null, 'x"y\\z\n\t'], '2': { a: -0.1, z: 1e21, y: 1e-7 }, s: 'zażółć', n: 0.30000000000000004 };
    return { json: JSON.stringify(v), out: JSON.stringify(v) };
  })(),
  keys: (() => {
    const o = JSON.parse('{"b":1,"2":2,"a":3,"1":4,"01":5,"4294967295":6}');
    return { json: '{"b":1,"2":2,"a":3,"1":4,"01":5,"4294967295":6}', keys: Object.keys(o) };
  })(),
  sort: (() => {
    const arr = Array.from({ length: 60 }, (_, i) => ({ id: i, v: Math.floor(r() * 5) }));
    return { input: arr, output: [...arr].sort((a, b) => a.v - b.v).map((x) => x.id) };
  })(),
};
mkdirSync('godot/tests/fixtures', { recursive: true });
writeFileSync('godot/tests/fixtures/js_semantics.json', JSON.stringify(out));
console.log('godot/tests/fixtures/js_semantics.json', JSON.stringify(out).length, 'B');
