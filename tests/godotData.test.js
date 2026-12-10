// Etap 6a: jedno źródło danych – godot/data/ musi być dokładną kopią src/data/ (npm run sync-data).
import { describe, it, expect } from 'vitest';
import { dataDiff } from '../scripts/sync-data.js';

describe('dane Godota', () => {
  it('godot/data jest identyczne z src/data', () => {
    expect(dataDiff()).toEqual([]);
  });
});
