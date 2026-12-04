// Każdy kod błędu, który symulacja może zwrócić graczowi (fail('kod') / { error: 'kod' }), ma polski tekst w src/ui/texts.js.
import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ERRORS } from '../src/ui/texts.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function simFiles(dir) {
  const out = [];
  for (const f of fs.readdirSync(dir)) {
    const p = path.join(dir, f);
    if (fs.statSync(p).isDirectory()) out.push(...simFiles(p));
    else if (p.endsWith('.js')) out.push(p);
  }
  return out;
}

describe('teksty błędów', () => {
  it('każdy kod błędu z symulacji ma tekst po polsku', () => {
    const re = /(?:fail\(|\berror:\s*)'([a-zA-Z]+)'/g;
    const missing = [];
    for (const file of simFiles(path.join(root, 'src/sim'))) {
      // bez komentarzy (tam bywa przykładowe „error: 'kod'”)
      const src = fs.readFileSync(file, 'utf8').split('\n').filter((l) => !/^\s*(\/\/|\*|\/\*)/.test(l)).join('\n');
      for (const m of src.matchAll(re)) if (!ERRORS[m[1]]) missing.push(`${m[1]} (${path.relative(root, file)})`);
    }
    expect(missing).toEqual([]);
  });
});
