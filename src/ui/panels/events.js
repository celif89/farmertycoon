// Okno zdarzenia losowego: obrazek (ikona), tekst z humorem i przyciski decyzji.
import { el } from '../dom.js';
import { btn } from '../windows.js';
import { zl } from '../texts.js';

/**
 * @param evt zdarzenie z symulacji (eventHappened / eventForewarned / contestResult / eventExpired)
 */
export function eventPanel(evt, game) {
  const buttons = [];
  const close = () => game.windows.close();
  const choose = (choice) => {
    const r = game.dispatch({ type: 'eventChoice', eventId: evt.eventId, choice });
    if (r.ok) close();
  };
  const active = game.sim.state.events.active.find((a) => a.id === evt.eventId);
  if (evt.type === 'eventHappened' && active) {
    if (evt.defId === 'disease') {
      buttons.push(btn(`👨‍⚕️ Wezwij weterynarza (${zl(evt.vetPrice)})`, () => choose('vet'), 'btn-primary'), btn('Przeczekamy', () => choose('wait')));
    } else if (evt.defId === 'wholesaler') {
      const enough = game.player.inventory.egg >= evt.qty;
      const sell = btn(`🚚 Sprzedaj ${evt.qty} jajek (${zl(evt.qty * evt.price)})`, () => choose('accept'), 'btn-primary');
      sell.disabled = !enough;
      buttons.push(sell, btn('Zastanowię się', close), btn('Nie, dziękuję', () => choose('reject')));
      if (!enough) buttons.push(el('div', { class: 'note warn' }, `Masz tylko ${game.player.inventory.egg} jajek. Oferta ważna do jutra – możesz wrócić (panel „Na dziś”).`));
    } else if (evt.defId === 'festival') {
      buttons.push(btn('🏆 Zgłaszam kurę do konkursu!', () => choose('enter'), 'btn-primary'), btn('Nie tym razem', () => choose('skip')), btn('🎪 Pokaż festyn', () => { close(); game.view.focusOn('market', 30); }));
    } else if (evt.defId === 'collector') {
      buttons.push(btn('🚐 Idę do kolekcjonera', () => { close(); game.openCollector(); }, 'btn-primary'), btn('Później', close));
    } else if (evt.defId === 'cowEscape') {
      const P = game.data.events.defs.cowEscape.params;
      buttons.push(btn(`💰 Zapłać za szkody (${zl(active.fine)})`, () => choose('pay'), 'btn-primary'),
        btn(`🥬 Oddaj ${P.cropQty} kapusty albo ${P.altQty} kg ziemniaków`, () => choose('crop')),
        btn('🙈 Udaj, że to nie twoja krowa', () => choose('ignore')));
    } else if (evt.defId === 'drought') {
      buttons.push(btn(`🚛 Zamów beczkowóz (${zl(active.price)})`, () => choose('tanker'), 'btn-primary'), btn('Poczekam na deszcz', () => choose('wait')));
    } else if (evt.defId === 'harvestBreakdown') {
      const R = game.data.machines.repair;
      buttons.push(btn(`⚡ Mechanik od razu (${zl(R.fast.price)})`, () => choose('mechanic'), 'btn-primary'),
        btn(`🐢 Tania naprawa (${zl(R.slow.price)}, 2 dni)`, () => choose('slow')),
        btn('🚜 Wynajmij kombajn na jutro', () => choose('combine')));
    } else if (evt.defId === 'flies') {
      buttons.push(btn(`🧴 Opryskaj oborę (${zl(game.data.events.defs.flies.params.sprayPrice)})`, () => choose('spray'), 'btn-primary'), btn('Przeczekamy', () => choose('wait')));
    } else if (evt.defId === 'dozynki') {
      buttons.push(btn('🏆 Zgłaszam dynię i krowę do konkursów!', () => choose('enter'), 'btn-primary'), btn('Tylko popatrzę', () => choose('skip')));
    } else if (evt.defId === 'hornets') {
      // etap 5: szerszenie przy ulach
      const P = game.data.events.defs.hornets.params;
      buttons.push(btn(`🪤 Powieś pułapki (${zl(P.trapPrice)})`, () => choose('trap'), 'btn-primary'),
        btn('🚪 Zwęź wylotki', () => choose('reduce')),
        btn('Przeczekamy', () => choose('wait')));
    } else if (evt.defId === 'rabbitEscape') {
      buttons.push(btn('🏃 Łapię uciekiniera!', () => choose('catch'), 'btn-primary'),
        btn(`💰 Zapłać sąsiadowi (${zl(active.fine)})`, () => choose('pay')),
        btn('🙈 Machnę ręką', () => choose('ignore')));
    } else if (evt.defId === 'honeyFestival') {
      const has = game.data.events.defs.honeyFestival.params.items.some((i) => (game.player.inventory[i] ?? 0) > 0);
      const enter = btn('🍯 Zgłaszam miód do konkursu!', () => choose('enter'), 'btn-primary');
      enter.disabled = !has;
      buttons.push(enter, btn('Tylko popatrzę', () => choose('skip')));
      if (!has) buttons.push(el('div', { class: 'note warn' }, 'Do konkursu potrzebny jest choć jeden słoik miodu (albo wosk, pyłek) w magazynie.'));
    } else if (evt.defId === 'roofHen') {
      buttons.push(btn('⛪ Pokaż kurę na dachu', () => { close(); game.view.focusOn('church', 26); }, 'btn-primary'));
    }
  }
  if (!buttons.length) buttons.push(btn(evt.defId === 'fox' ? 'Trudno… 😢' : 'Dobrze', close, 'btn-primary'));
  const body = el('div', { class: 'event' },
    el('div', { class: 'event-icon' }, evt.icon ?? '📯'),
    el('p', { class: 'event-text' }, evt.text),
    evt.type === 'eventForewarned' ? el('p', { class: 'note' }, 'To tylko zapowiedź – jeszcze możesz się przygotować.') : null,
    el('div', { class: 'row buttons center event-buttons' }, ...buttons));
  return { kind: `event:${evt.eventId ?? evt.type}`, title: `${evt.icon ?? ''} ${evt.title ?? 'Wieści ze wsi'}`, className: 'event-window', body };
}
