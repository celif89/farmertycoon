// Zapis w przeglądarce (localStorage) oraz eksport/import pliku zapisu.
// Etap 5: dwa miejsca zapisu (sloty), żeby piaskownica nie nadpisywała zwykłej gry:
//   'main'    – swobodna gra i scenariusz (stary klucz – stare zapisy wczytują się jak dawniej),
//   'sandbox' – piaskownica.
// Do tego: który slot był ostatnio grany, krótki opis zapisu (do menu) i – osobno od gry – postęp scenariuszy.
const KEYS = { main: 'kokoszkowo.save.v1', sandbox: 'kokoszkowo.save.sandbox' };
const INFO_KEY = (slot) => `kokoszkowo.saveinfo.${slot}`;
const SLOT_KEY = 'kokoszkowo.slot';
const SCENARIOS_KEY = 'kokoszkowo.scenarios';

const keyOf = (slot) => KEYS[slot] ?? KEYS.main;

export function saveToLocal(text, slot = 'main', info = null) {
  try {
    localStorage.setItem(keyOf(slot), text);
    if (info) localStorage.setItem(INFO_KEY(slot), JSON.stringify(info));
    localStorage.setItem(SLOT_KEY, slot);
    return true;
  } catch (err) {
    console.warn('Nie udało się zapisać gry w przeglądarce:', err);
    return false;
  }
}

export function loadFromLocal(slot = 'main') {
  try {
    return localStorage.getItem(keyOf(slot));
  } catch {
    return null;
  }
}

export function clearLocal(slot = 'main') {
  try {
    localStorage.removeItem(keyOf(slot));
    localStorage.removeItem(INFO_KEY(slot));
  } catch {
    /* brak dostępu – trudno */
  }
}

/** Slot ostatnio granej gry ('main' albo 'sandbox'). */
export function lastSlot() {
  try {
    const s = localStorage.getItem(SLOT_KEY);
    return KEYS[s] ? s : 'main';
  } catch {
    return 'main';
  }
}

export function hasSave(slot) {
  return Boolean(loadFromLocal(slot));
}

/** Krótki opis zapisu w slocie (tryb, start, kod wsi, dzień) – do menu; null, gdy brak. */
export function saveInfo(slot) {
  try {
    if (!localStorage.getItem(keyOf(slot))) return null;
    return JSON.parse(localStorage.getItem(INFO_KEY(slot)) ?? 'null') ?? {};
  } catch {
    return null;
  }
}

/** Postęp scenariuszy: { [id]: { stars, wins, tries } } – osobno od zapisu gry. */
export function loadScenarioProgress() {
  try {
    const p = JSON.parse(localStorage.getItem(SCENARIOS_KEY) ?? '{}');
    return p && typeof p === 'object' ? p : {};
  } catch {
    return {};
  }
}

export function saveScenarioProgress(progress) {
  try {
    localStorage.setItem(SCENARIOS_KEY, JSON.stringify(progress));
    return true;
  } catch {
    return false;
  }
}

/** Pobranie pliku zapisu na dysk. */
export function exportFile(text, day) {
  const blob = new Blob([text], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = `kokoszkowo-zapis-dzien-${day}.json`;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

/** Wybór pliku zapisu z dysku. Zwraca Promise z treścią pliku (albo null, gdy anulowano). */
export function importFile() {
  return new Promise((resolve, reject) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = '.json,application/json';
    input.addEventListener('change', () => {
      const file = input.files?.[0];
      if (!file) return resolve(null);
      file.text().then(resolve, reject);
    });
    input.click();
  });
}
