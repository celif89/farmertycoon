// Menu gry: zapis, wczytanie, nowa gra, eksport/import, samouczek, poziom trudności, sterowanie.
import { el } from '../dom.js';
import { section, btn, resetWindowLayout } from '../windows.js';
import { saveInfo } from '../storage.js';
import { copyText, describeLines, worldDescNode } from './newgame.js';
import { readTouchLog, clearTouchLog } from '../tapGuard.js';

const MODE_NAMES = { free: '🌻 Swobodna gra', scenario: '📖 Scenariusz', sandbox: '🏖️ Piaskownica' };

/** Etap 5: co to za gra – tryb, start, kod wsi (z kopiowaniem) i opis wsi; przejście do drugiego zapisu. */
function gameInfoSection(game) {
  const d = game.data;
  const st = game.sim.state;
  const mode = st.mode?.type ?? 'free';
  const start = d.starts.starts[game.player.development?.start];
  const scen = st.scenario ? d.scenarios.scenarios[st.scenario.id] : null;
  const code = st.world?.code;
  const other = game.slot === 'sandbox' ? 'main' : 'sandbox';
  const info = saveInfo(other);
  const otherName = other === 'sandbox' ? '🏖️ Przejdź do piaskownicy' : '🌻 Wróć do zwykłej gry';
  const otherDesc = info ? [info.mode === 'scenario' ? `scenariusz` : null, d.starts.starts[info.start]?.name, info.code, info.day ? `dzień ${info.day}` : null].filter(Boolean).join(' · ') : '';
  return section('Ta gra',
    el('div', { class: 'game-info' },
      el('div', {}, el('b', {}, MODE_NAMES[mode] ?? mode), scen ? ` – ${scen.icon} ${scen.name}` : '', start ? ` · start: ${start.icon} ${start.name}` : ''),
      code ? el('div', { class: 'row code-share' }, el('span', {}, '🗺️ Kod wsi: ', el('b', { class: 'code-big' }, code)),
        btn('📋 Kopiuj', async () => {
          const ok = await copyText(code);
          game.toasts.show(ok ? `📋 Skopiowano kod wsi: ${code}` : `Kod wsi: ${code} – przepisz go ręcznie.`, ok ? 'good' : 'info');
        }, 'btn-small')) : el('div', { class: 'note' }, 'Klasyczne Kokoszkowo (gra sprzed etapu 5 – bez kodu wsi).'),
      st.world ? el('details', { class: 'world-details' }, el('summary', {}, '🔎 Jaka to wieś? ▾'), el('div', { class: 'world-desc' }, ...worldDescNode(describeLines(d, st.world)))) : null,
      el('div', { class: 'row buttons' },
        scen ? btn('🎯 Cele scenariusza', () => game.openScenario()) : null,
        info ? btn(otherName, () => game.switchSlot(other)) : null),
      info ? el('div', { class: 'note' }, `Drugi zapis: ${otherDesc}`) : null));
}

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
      btn('🩺 Dziennik problemów', () => game.windows.open(touchLogPanel(game))),
    ),
    gameInfoSection(game),
    section(`Poziom trudności: ${current}`, easier.length
      ? el('div', { class: 'row buttons' }, ...easier.map((l) => btn(`Obniż na „${l.name}”`, () => { game.dispatch({ type: 'setDifficulty', level: l.id }); game.windows.close(); })))
      : el('p', { class: 'note' }, 'Łatwiej już się nie da. 🙂')),
    section('Wielkość interfejsu', el('div', { class: 'row buttons' }, ...[0.8, 1, 1.2, 1.4].map((v) => btn(`${Math.round(v * 100)}%`, () => { game.setUiScale(v); game.windows.close(); game.windows.open(menuPanel(game)); }, game.uiScale === v ? 'btn-primary' : '')))),
    section('Okna',
      el('div', { class: 'row buttons' },
        ...[['compact', '▤ Kompaktowe'], ['normal', '▢ Normalne']].map(([m, name]) => btn(name, () => { game.setDensity(m); game.windows.close(); game.windows.open(menuPanel(game)); }, game.density === m ? 'btn-primary' : '')),
        btn('↺ Przywróć układ okien', () => { resetWindowLayout(); game.windows.close(); game.windows.open(menuPanel(game)); })),
      el('p', { class: 'note' }, 'Okna pamiętają miejsce i rozmiar. Rozmiar zmienisz, ciągnąc za prawą albo dolną krawędź okna (lub róg ◢); dwuklik w róg – rozmiar domyślny.')),
    section('Grafika',
      el('div', { class: 'row buttons' }, ...[['auto', 'Automatycznie'], ['high', 'Ładna'], ['balanced', 'Średnia'], ['fast', 'Szybka']].map(([q, name]) => btn(name, () => { game.setQuality(q); game.windows.close(); game.windows.open(menuPanel(game)); }, game.quality === q ? 'btn-primary' : ''))),
      el('p', { class: 'note' }, 'Gdy gra się tnie (np. na starszym tablecie), wybierz „Średnia” albo „Szybka”. Na wynik gry nie ma to wpływu.'),
      game.canFullscreen ? btn('⛶ Pełny ekran', () => game.toggleFullscreen()) : ''),
    section('Tablet',
      el('ul', { class: 'controls' },
        el('li', {}, el('b', {}, 'Jeden palec'), ' – przesuwanie widoku, ', el('b', {}, 'stuknięcie'), ' – jak kliknięcie'),
        el('li', {}, el('b', {}, 'Dwa palce'), ' – rozsuń / zsuń, żeby przybliżyć / oddalić; skręć palcami, żeby obrócić widok'),
        el('li', {}, 'Przyciski w lewym dolnym rogu: ＋ / － zoom, ↺ ↻ obrót, 🏠 powrót do gospodarstwa, ⛶ pełny ekran'),
        el('li', {}, 'Budowa: podgląd stoi na środku ekranu – przesuń mapę, aż będzie zielony, i stuknij ', el('b', {}, 'Postaw')),
        el('li', {}, 'Najwygodniej: w przeglądarce „Udostępnij → Do ekranu początkowego” – gra otworzy się na całym ekranie jak aplikacja.'),
      )),
    section('Klawiatura i mysz',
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

/**
 * Dziennik problemów (po błędach z tabletu): błędy gry i to, co strażnik stuknięć naprawił w locie. Gracz kopiuje tekst
 * i przesyła go – po nim widać, które okno i który element „zjadał” dotyk.
 */
export function touchLogPanel(game) {
  const list = readTouchLog();
  const g = game.tapGuard?.stats ?? {};
  const ua = navigator.userAgent;
  const text = [
    `Kokoszkowo – dziennik problemów (${new Date().toISOString().slice(0, 16)})`,
    `Urządzenie: ${ua}`,
    `Ekran: ${innerWidth}×${innerHeight}, skala interfejsu ${game.uiScale ?? 1}, grafika ${game.quality}`,
    `Wersja gry: ${game.buildId ?? '?'}`,
    `Grafika: ${(() => { try { return game.view.gpuStats(); } catch { return '?'; } })()}`,
    `Ta sesja: stuknięć ${g.taps ?? 0}, uratowanych kliknięć ${g.rescued ?? 0}, stuknięć „w nic” ${g.lost ?? 0}, odblokowań ${g.unlocks ?? 0}`,
    ...list.map((e) => `${e.at} dz.${e.day ?? '?'} ${e.kind}${e.win ? ` [okno ${e.win}]` : ''}${e.fingers ? ` palce:${e.fingers}` : ''}${e.el ? ` → ${e.el}` : ''}${e.ms ? ` ${e.ms} ms` : ''}`),
  ].join('\n');
  const box = el('textarea', { class: 'touch-log', readonly: 'readonly', rows: '10' });
  box.value = text;
  const body = el('div', { class: 'menu' },
    el('p', { class: 'note' }, list.length
      ? 'Tu gra zapisuje błędy i chwile, gdy tablet „zgubił” stuknięcie. Skopiuj tekst i wyślij go – pomoże znaleźć przyczynę.'
      : 'Pusto – na razie żadnych kłopotów. 👍'),
    box,
    el('div', { class: 'row buttons center' },
      btn('📋 Kopiuj', async () => {
        const ok = await copyText(text);
        game.toasts.show(ok ? '📋 Skopiowano dziennik problemów.' : 'Nie udało się skopiować – zaznacz tekst palcem.', ok ? 'good' : 'info');
      }, 'btn-primary'),
      btn('🧹 Wyczyść', () => { clearTouchLog(); game.windows.open(touchLogPanel(game)); }),
      btn('Wróć', () => game.windows.open(menuPanel(game)))));
  return { kind: 'touchlog', title: '🩺 Dziennik problemów', body };
}
