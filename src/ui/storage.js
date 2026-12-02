// Zapis w przeglądarce (localStorage) oraz eksport/import pliku zapisu.
const KEY = 'kokoszkowo.save.v1';

export function saveToLocal(text) {
  try {
    localStorage.setItem(KEY, text);
    return true;
  } catch (err) {
    console.warn('Nie udało się zapisać gry w przeglądarce:', err);
    return false;
  }
}

export function loadFromLocal() {
  try {
    return localStorage.getItem(KEY);
  } catch {
    return null;
  }
}

export function clearLocal() {
  try {
    localStorage.removeItem(KEY);
  } catch {
    /* brak dostępu – trudno */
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
