// Kanoniczny zapis stanu gry do testu zgodności JS ↔ Godot.
// MUSI dawać ten sam tekst co J.canon() w godot/sim/js.gd:
//   klucze posortowane, klucze z null/undefined pominięte, liczby jako Math.round(x * 1e6) (całkowite),
//   bardzo duże liczby jako "E" + String(x), teksty w cudzysłowie (escapowane tylko \ " i znaki < 0x20).
import { createHash } from 'node:crypto';

export function canonNum(x) {
  if (Number.isNaN(x)) return 'NaN';
  if (!Number.isFinite(x)) return x > 0 ? 'Inf' : '-Inf';
  if (Math.abs(x) >= 1e12) return `E${String(x)}`;
  const r = Math.round(x * 1e6);
  return String(r === 0 ? 0 : r);
}

export function canonStr(s) {
  let b = s.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
  b = b.replace(/[\u0000-\u001f]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, '0')}`);
  return `"${b}"`;
}

export function canon(v) {
  const out = [];
  const walk = (x) => {
    if (x === null || x === undefined) out.push('null');
    else if (typeof x === 'boolean') out.push(x ? 'true' : 'false');
    else if (typeof x === 'number') out.push(canonNum(x));
    else if (typeof x === 'string') out.push(canonStr(x));
    else if (Array.isArray(x)) {
      out.push('[');
      x.forEach((y, i) => {
        if (i) out.push(',');
        walk(y);
      });
      out.push(']');
    } else if (typeof x === 'object') {
      const keys = Object.keys(x).filter((k) => x[k] !== null && x[k] !== undefined).sort();
      out.push('{');
      keys.forEach((k, i) => {
        if (i) out.push(',');
        out.push(canonStr(k), ':');
        walk(x[k]);
      });
      out.push('}');
    } else out.push(canonStr(String(x)));
  };
  walk(v);
  return out.join('');
}

export function hashOf(v) {
  return createHash('sha1').update(canon(v), 'utf8').digest('hex').slice(0, 16);
}
