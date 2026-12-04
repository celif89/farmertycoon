// Akcje gracza etapu 5 używane w kilku miejscach (okna, klik na mapie) – zawsze przez game.dispatch.
import { zl } from './texts.js';

/** Miodobranie z jednego ula albo ze wszystkich (hiveId null) + podsumowanie w dymku. */
export function harvestHoney(game, hiveId = null) {
  const r = game.dispatch({ type: 'harvestHoney', hiveId });
  if (!r.ok) return r;
  const data = game.data;
  const byType = {};
  let wax = 0;
  for (const e of r.events) {
    if (e.type !== 'honeyHarvested') continue;
    byType[e.honeyType] = (byType[e.honeyType] ?? 0) + e.jars;
    wax += e.wax ?? 0;
  }
  const parts = Object.entries(byType).map(([t, n]) => `${n}× ${data.bees.honeyTypes[t]?.name.toLowerCase() ?? t}`);
  const fresh = r.events.filter((e) => e.isNew).map((e) => data.bees.honeyTypes[e.honeyType]?.name);
  game.toasts.show(`🍯 Miodobranie: ${parts.join(', ')}${wax >= 0.05 ? ` + ${Math.round(wax * 10) / 10} kg wosku` : ''}.`, 'good', 4000);
  if (fresh.length) {
    game.fly?.confetti?.(40);
    game.toasts.show(`📖 Nowy miód w Księdze miodów: ${[...new Set(fresh)].join(', ')}!`, 'good', 5000);
  }
  return r;
}

/** Łapanie roju (przycisk w oknie pasieki albo stuknięcie roju na drzewie). */
export function catchSwarm(game) {
  const r = game.dispatch({ type: 'catchSwarm' });
  if (r.ok) {
    game.fly?.confetti?.(30);
    game.toasts.show('🐝 Złapany! Rój zamieszkał w wolnym ulu – darmowa nowa rodzina.', 'good', 4000);
  }
  return r;
}

/** Resztki spod jednego domu (stuknięcie wiadra na mapie) albo wszystkie. */
export function collectScraps(game, houseId = null) {
  const r = game.dispatch({ type: 'collectScraps', houseId });
  if (r.ok) game.toasts.show(`🪣 Resztki do koryta: ${r.events[0].buckets} ${r.events[0].buckets === 1 ? 'wiadro' : 'wiadra'}. Świnka zadowolona!${r.events[0].rep ? ' Sąsiedzi też.' : ''}`, 'good', 2500);
  return r;
}

/** Remont zrujnowanej stodoły. */
export function repairRuin(game, featureId) {
  const r = game.dispatch({ type: 'repairRuin', featureId });
  if (r.ok) {
    game.fly?.confetti?.(40);
    game.toasts.show(`🔨 Stodoła wyremontowana za ${zl(r.events[0].price)}! Stoi jak nowa.`, 'good', 4000);
  }
  return r;
}
