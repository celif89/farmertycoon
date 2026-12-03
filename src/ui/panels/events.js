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
