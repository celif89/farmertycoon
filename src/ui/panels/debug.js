// Panel testowy (F9) – tylko w trybie deweloperskim (npm run dev) albo z ?debug=1 w adresie.
// Przeskakiwanie czasu, pieniądze, PD, wywoływanie zdarzeń, rzadkie wylęgi.
import { el } from '../dom.js';
import { section, btn } from '../windows.js';

export function debugPanel(game) {
  const d = game.data;
  const DAY = d.balance.time.minutesPerDay;
  const jump = (minutes) => game.skipTime(minutes);
  const toNextMarket = () => {
    const s = game.sim;
    for (let i = 0; i < DAY * 8; i++) {
      if (s.state.market.session.open) break;
      s.step();
    }
  };
  const toSeason = (idx) => {
    const cal = game.sim.calendar;
    const per = d.balance.time.daysPerSeason;
    let days = ((idx - cal.seasonIndex + 4) % 4) * per - (cal.dayInSeason - 1);
    if (days <= 0) days += per * 4;
    jump(days * DAY - (game.sim.state.time.minute % DAY) + 9 * 60);
  };
  const body = el('div', { class: 'debug' },
    section('⏩ Czas', el('div', { class: 'row buttons' },
      btn('+1 h', () => jump(60)), btn('+6 h', () => jump(360)), btn('+1 dzień', () => jump(DAY)), btn('+1 tydzień', () => jump(DAY * 7)),
      btn('Do najbliższego targu', toNextMarket),
      btn('Prędkość ×16', () => game.setSpeed(16)), btn('Prędkość ×64', () => game.setSpeed(64)))),
    section('🍂 Pora roku', el('div', { class: 'row buttons' }, ...d.balance.time.seasons.map((s, i) => btn(`${s.icon} ${s.name}`, () => toSeason(i))))),
    section('🐝 Starty, pasieka, króliki (etap 5)',
      el('div', { class: 'row buttons' }, ...d.starts.order.map((id) => btn(`🆕 Nowa gra: ${d.starts.starts[id].icon} ${d.starts.starts[id].name}`, () => game.startNewGame({ mode: 'free', start: id })))),
      el('div', { class: 'row buttons' },
        btn('🌸 Przewiń do wiosny', () => game.debugSkipToSeasonDay(0, 1)),
        btn('🐝 Przewiń do rójki', () => game.debugSkipToSeasonDay(0, 5)),
        btn('🍯 Przewiń do miodobrania', () => game.debugSkipToSeasonDay(1, 4)),
        btn('🐝 Rójka teraz', () => game.debugSwarmNow()),
        btn('🐝 Szerszenie', () => { game.windows.close(); game.sim.forceEvent('hornets', game.playerId); }),
        btn('🐇 Króliki: młode teraz', () => game.debugKitsNow()),
        btn('🌳 Odblokuj całe drzewko rozwoju', () => game.debugUnlockTree())),
      el('div', { class: 'row buttons' },
        btn('🗺️ Pokaż seed / kod świata', () => {
          const st = game.sim.state;
          game.toasts.show(`🗺️ Kod wsi: ${st.world?.code ?? '— (klasyczne Kokoszkowo)'} · ziarno: ${st.seed} · tryb: ${st.mode?.type ?? 'free'}${st.scenario ? ` (${st.scenario.id})` : ''} · start: ${game.player.development?.start ?? '?'}`, 'info', 8000);
        }),
        btn('🏆 Wygraj scenariusz', () => game.debugScenarioEnd('win')),
        btn('❌ Przegraj scenariusz', () => game.debugScenarioEnd('lose')))),
    section('🎲 Zdarzenia', el('div', { class: 'row buttons' }, ...Object.entries(d.events.defs).map(([id, def]) => btn(`${def.icon} ${def.title}`, () => {
      game.windows.close();
      game.sim.forceEvent(id, game.playerId);
    })))),
    section('🎁 Prezenty', el('div', { class: 'row buttons' },
      btn('+100 zł', () => { game.player.cash += 100; }),
      btn('+300 PD', () => game.debugXp(300)),
      btn('+20 jajek', () => { game.player.inventory.egg += 20; }),
      btn('Kwoka z jajkami', () => game.debugBrood()),
      btn('🌟 Wylęg Złotopióry', () => game.debugRareHatch('golden')),
      btn('👑 Wylęg czubatki', () => game.debugRareHatch('crested')),
      btn('🟢 Kura zielononóżka', () => game.debugGiveBreed('greenleg')),
      btn('+1000 PD', () => game.debugXp(1000)))),
    section('🌾 Pole i obora (etap 4)', el('div', { class: 'row buttons' },
      btn('🔓 Odblokuj pole i oborę', () => game.debugUnlockFarm()),
      btn('🚜 Daj ciągnik', () => game.debugGiveTractor()),
      btn('🌱 Przyspiesz wzrost upraw', () => game.debugGrow(0.35)),
      btn('🧺 Żniwa teraz', () => game.debugGrow(1)),
      btn('⛈️ Burza', () => game.debugWeather('storm')),
      btn('🔥 Susza', () => game.debugWeather('drought')),
      btn('🌨️ Grad', () => game.debugWeather('hail')),
      btn('🐮 Krowa rodzi', () => game.debugCowBirth()),
      btn('🏭 Rozbudowane gospodarstwo', () => { game.windows.close(); game.debugBigFarm(); }))),
    el('p', { class: 'note' }, 'Panel dla testów – nie psuje zapisu, ale gra przestaje być uczciwa 😉'));
  return { kind: 'debug', title: '🧪 Panel testowy (F9)', className: 'debug-window', body };
}
