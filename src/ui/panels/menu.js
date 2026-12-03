// Menu gry: zapis, wczytanie, nowa gra, eksport/import, samouczek, poziom trudności, sterowanie.
import { el } from '../dom.js';
import { section, btn } from '../windows.js';

export function menuPanel(game) {
  const st = game.sim.state.settings.difficulty;
  const easier = game.data.difficulty.levels.filter((l) => l.rank < st.rank);
  const current = st.level === 'custom' ? 'Własne ustawienia' : game.data.difficulty.levels.find((l) => l.id === st.level)?.name;
  const body = el('div', { class: 'menu' },
    el('div', { class: 'menu-buttons' },
      btn('▶ Wróć do gry', () => game.windows.close(), 'btn-primary'),
      btn('💾 Zapisz grę', () => game.saveGame(true)),
      btn('📂 Wczytaj grę', () => game.loadGame()),
      btn('🆕 Nowa gra', () => game.openNewGame()),
      btn('⬇️ Eksportuj zapis do pliku', () => game.exportSave()),
      btn('⬆️ Importuj zapis z pliku', () => game.importSave()),
      btn('🎓 Samouczek od nowa', () => game.restartTutorial()),
    ),
    section(`Poziom trudności: ${current}`, easier.length
      ? el('div', { class: 'row buttons' }, ...easier.map((l) => btn(`Obniż na „${l.name}”`, () => { game.dispatch({ type: 'setDifficulty', level: l.id }); game.windows.close(); })))
      : el('p', { class: 'note' }, 'Łatwiej już się nie da. 🙂')),
    section('Wielkość interfejsu', el('div', { class: 'row buttons' }, ...[0.8, 1, 1.2].map((v) => btn(`${Math.round(v * 100)}%`, () => game.setUiScale(v), game.uiScale === v ? 'btn-primary' : '')))),
    section('Sterowanie',
      el('ul', { class: 'controls' },
        el('li', {}, el('b', {}, 'Przeciągnij myszą'), ' lub ', el('b', {}, 'WASD / strzałki'), ' – przesuwanie widoku'),
        el('li', {}, el('b', {}, 'Kółko myszy'), ' – przybliżanie i oddalanie'),
        el('li', {}, el('b', {}, 'Q / E'), ' – obrót kamery o 90°'),
        el('li', {}, el('b', {}, 'Spacja'), ' – pauza, ', el('b', {}, '1 / 2 / 3 / 4'), ' – prędkość ×1 / ×2 / ×4 / ×8'),
        el('li', {}, el('b', {}, 'K'), ' – umiejętności, ', el('b', {}, 'B'), ' – budowa (', el('b', {}, 'R'), ' obraca), ', el('b', {}, 'I'), ' – statystyki, ', el('b', {}, 'O'), ' – zamówienia'),
        el('li', {}, el('b', {}, 'Esc'), ' – zamknij okno / menu. Okna można przeciągać za nagłówek.'),
        el('li', {}, el('b', {}, 'Kliknij'), ' kurnik, sklep, targ, tablicę ogłoszeń albo Krysię; kliknij kurę, by ją zaczepić'),
      ),
    ),
    el('p', { class: 'note' }, 'Gra zapisuje się sama co dzień gry i przy zamykaniu strony.'),
  );
  return { kind: 'menu', title: '📜 Menu gry', body };
}
