// Zapis i wczytanie gry (czysty JSON – bez localStorage; o miejsce zapisu dba UI).
import { SAVE_VERSION } from './state.js';

/** Zamienia stan gry (i opcjonalne dane UI) na tekst JSON. */
export function serializeSave(state, extra = {}) {
  return JSON.stringify({ version: SAVE_VERSION, savedAt: new Date().toISOString(), state, ...extra });
}

/**
 * Odczytuje zapis. Rzuca Error z czytelnym komunikatem, gdy plik jest uszkodzony.
 * Tu w przyszłości dopiszemy migracje starszych wersji zapisu.
 */
export function deserializeSave(text) {
  let save;
  try {
    save = typeof text === 'string' ? JSON.parse(text) : text;
  } catch {
    throw new Error('Plik zapisu jest uszkodzony (to nie jest poprawny JSON).');
  }
  if (!save || typeof save !== 'object' || !save.state) throw new Error('To nie jest plik zapisu tej gry.');
  if (typeof save.version !== 'number') throw new Error('Zapis nie ma numeru wersji.');
  if (save.version > SAVE_VERSION) throw new Error('Zapis pochodzi z nowszej wersji gry.');
  const s = save.state;
  if (!s.player || !Array.isArray(s.hens) || !Array.isArray(s.coops) || !s.time) {
    throw new Error('Zapis jest niekompletny.');
  }
  return migrate(save);
}

function migrate(save) {
  // Wersja 1 to pierwsza wersja – nie ma czego migrować.
  save.state.version = SAVE_VERSION;
  save.version = SAVE_VERSION;
  return save;
}
