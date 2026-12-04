// Teksty i drobne klocki okien etapu 5: ogródek, króliki, pasieka, sad, stoisko, cechy działki.
import { el } from './dom.js';

export const RABBIT_ROLES = { doe: 'samica', buck: 'samiec', kit: 'młode' };

/** Ikona i nazwa pory roku z balance.json. */
export function seasonOf(data, id) {
  return data.balance.time.seasons.find((s) => s.id === id) ?? { icon: '', name: id };
}

/** Co robić w pasiece w tej porze roku (rytm roku pszczelarza). */
export const BEE_SEASON_TIPS = {
  spring: 'Wiosna: rodziny rosną. Przeglądaj ule co kilka dni – świeży przegląd zmniejsza ryzyko rójki. Silna rodzina może się wyroić!',
  summer: 'Lato: czas miodobrania. Pilnuj poidła i szerszeni (zwężony wylotek pomaga).',
  autumn: 'Jesień: przygotowanie do zimy – dokarm słabe rodziny syropem (zapas na zimę ok. 10 kg) i zwęź wylotki przed myszami.',
  winter: 'Zima: pszczoły śpią w kłębie. Nie otwieraj uli. Słabe rodziny bez zapasów mogą się osypać – dokarm syropem.',
};

/** Rodzaj cechy działki → krótki opis (worldgen.json → features.defs). */
export function featureInfo(data, type) {
  const d = data.worldgen?.features?.defs?.[type];
  return { icon: d?.icon ?? '📍', name: d?.name ?? type ?? 'miejsce', desc: d?.desc ?? '' };
}

/** Pasek 0..1 z podpisem (kompaktowy). */
export function bar(label, value, cls = '') {
  const v = Math.max(0, Math.min(1, value));
  return el('div', { class: 'mini-meter' }, el('span', { class: 'mini-meter-label' }, label),
    el('div', { class: 'meter' }, el('div', { class: `meter-fill ${cls}`, style: `width:${Math.round(v * 100)}%` })));
}

/** Plakietka rzadkości (zwykła / rasowa / rzadka / legendarna). */
export function rarityTag(data, rarityId) {
  const r = data.breeds.rarities.find((x) => x.id === rarityId);
  return r && r.rank > 0 ? el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name) : null;
}

/** Kolorowy „słoik” z rodzajem miodu. */
export function honeyChip(data, type, text) {
  const t = data.bees.honeyTypes[type];
  return el('span', { class: 'honey-chip', title: t?.desc ?? '' }, el('i', { style: `background:${t?.color ?? '#e8a830'}` }), `${t?.name ?? type}${text ? ` ${text}` : ''}`);
}

export const pct = (v) => `${Math.round(Math.max(0, Math.min(1, v)) * 100)}%`;
export const kg = (v) => `${Math.round(v * 10) / 10} kg`;
