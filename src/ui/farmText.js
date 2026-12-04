// Teksty i drobne pomocniki interfejsu dla pola, łąki, obory i chlewika (etap 4).
import { el } from './dom.js';
import { zl } from './texts.js';

export const ACTION_NAMES = { plow: 'Orka', sow: 'Siew', fertilize: 'Nawożenie', weed: 'Pielenie', harvest: 'Zbiór', mow: 'Koszenie', water: 'Podlewanie' };
export const ACTION_ICONS = { plow: '🪓', sow: '🌱', fertilize: '💩', weed: '🌿', harvest: '🧺', mow: '🌾', water: '🚿' };
export const SOIL_NAMES = { grass: 'darń (trzeba zaorać)', plowed: 'zaorany', sown: 'obsiany', stubble: 'ściernisko' };
export const PHASE_NAMES = ['kiełki', 'młode rośliny', 'dojrzewa', 'gotowe do zbioru!'];
export const ROLE_NAMES = { cow: 'krowa', bull: 'byk', calf: 'cielę', heifer: 'jałówka', fattener: 'tucznik', sow: 'maciora', piglet: 'warchlak', boar: 'knur', doe: 'samica', buck: 'samiec', kit: 'młode' };
export const BUILDING_ICONS = {
  cowshed: '🐄', pigsty: '🐖', barn: '🛖', granary: '🏛️', cellar: '🚪',
  // etap 5
  hutch: '🐇', pigPen: '🐷', hive: '🐝', beePavilion: '🏠', greenhouse: '🫧', roadStand: '🧺',
};

/** Nazwa i ikona towaru z items.json. */
export function itemLabel(data, item) {
  const d = data.items[item];
  return d ? `${d.icon} ${d.name}` : item;
}

/** Jednostka towaru. */
export function unitOf(item) {
  return { wheat: 'kg', barley: 'kg', potato: 'kg', milk: 'l', fuel: 'l', hay: 'bel', straw: 'bel', silage: 'kg', cabbage: 'szt.', pumpkin: 'szt.', manure: 'wozów', fertilizer: 'worków', feed: 'worków', rabbitManure: 'wiader', wax: 'kg', apple: 'kg', pear: 'kg', plum: 'kg', cherry: 'kg', strawberry: 'kg', carrot: 'kg', rapeseed: 'kg', buckwheat: 'kg' }[item] ?? 'szt.';
}

export function qtyText(item, qty) {
  const n = Math.round(qty * 10) / 10;
  return `${n} ${unitOf(item)}`;
}

/** Pogoda – ikona i nazwa (z gradem). */
export function weatherText(data, w) {
  if (!w) return '—';
  const def = data.weather.types[w.type];
  return `${def?.icon ?? '❔'} ${def?.name ?? w.type}${w.hail ? ' + grad!' : ''}`;
}

/** Wiersz z paskiem 0..1. */
export function meter(value, cls = '') {
  const v = Math.max(0, Math.min(1, value));
  return el('div', { class: 'meter' }, el('div', { class: `meter-fill ${cls}`, style: `width:${Math.round(v * 100)}%` }));
}

/** Pole liczbowe + przycisk („Sprzedaj [10] kg”). */
export function qtyButton(label, max, onGo, { step = 1, value = null, cls = 'btn-small' } = {}) {
  const input = el('input', { type: 'number', min: 1, step, class: 'qty-input', value: String(value ?? Math.max(1, Math.floor(max))) });
  const b = el('button', { class: `btn ${cls}`, onclick: () => { const n = Math.floor(Number(input.value)); if (n > 0) onGo(n); } }, label);
  b.disabled = max < 1;
  return el('span', { class: 'qty-btn' }, input, b);
}

export function moneyLine(label, value) {
  return el('div', { class: 'kv-line' }, el('span', {}, label), el('b', {}, zl(value)));
}

/** Godzina z ułamkiem → „9:30”. */
export function clockText(hour) {
  const h = Math.floor(hour);
  const m = Math.round((hour - h) * 60);
  return `${h}:${String(m).padStart(2, '0')}`;
}

/** Ikona gatunku zwierzęcia z farm.livestock (krowa, świnia, królik). */
export function speciesIcon(species) {
  if (species === 'cow' || species === 'bull' || species === 'calf') return '🐄';
  if (species === 'rabbit') return '🐇';
  return '🐖';
}
