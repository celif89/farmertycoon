// Pliki modeli .glb: istnieją, są poprawnym glTF 2.0 i mają klipy oraz materiały wpisane w src/data/models.json.
// (Samego wczytywania przez Three.js nie testujemy w Node – to robi gra; tu łapiemy literówki w nazwach.)
import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import models from '../src/data/models.json' with { type: 'json' };

/** Część JSON pliku .glb (nagłówek 12 bajtów + pierwszy fragment „JSON”). */
function readGlbJson(file) {
  const buf = fs.readFileSync(file);
  expect(buf.toString('ascii', 0, 4)).toBe('glTF');
  expect(buf.readUInt32LE(4)).toBe(2);
  const len = buf.readUInt32LE(12);
  expect(buf.toString('ascii', 16, 20)).toBe('JSON');
  return JSON.parse(buf.toString('utf8', 20, 20 + len));
}

const entries = Object.entries(models).filter(([k, v]) => !k.startsWith('_') && v?.file);

describe('modele .glb', () => {
  it('jest co najmniej jeden model (krowa)', () => {
    expect(entries.map(([k]) => k)).toContain('cow');
  });

  for (const [name, def] of entries) {
    it(`${name}: plik ${def.file} ma klipy i materiały z models.json`, () => {
      const file = path.join('public', def.file);
      expect(fs.existsSync(file)).toBe(true);
      const gltf = readGlbJson(file);
      const clips = (gltf.animations ?? []).map((a) => a.name);
      for (const clip of Object.values(def.clips ?? {})) expect(clips).toContain(clip);
      const mats = (gltf.materials ?? []).map((m) => m.name);
      for (const m of Object.values(def.materials ?? {})) expect(mats).toContain(m);
      expect(def.scale).toBeGreaterThan(0);
      expect(def.walkSpeed).toBeGreaterThan(0);
    });
  }
});
