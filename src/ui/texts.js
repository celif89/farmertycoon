// Wszystkie teksty interfejsu w jednym miejscu (łatwo poprawić lub przetłumaczyć).

export const ERRORS = {
  nestEmpty: 'W gnieździe nie ma jeszcze jajek.',
  feederFull: 'Karmnik jest pełny – kury mają co jeść.',
  noFeed: 'Nie masz worków paszy. Kup je w sklepie.',
  notEnoughItems: 'Nie masz tylu jajek.',
  notEnoughCash: 'Brakuje pieniędzy.',
  coopFull: 'Kurnik jest pełny – nie zmieści się więcej kur.',
  badQty: 'Nieprawidłowa ilość.',
  cannotSell: 'Sklep tego nie skupuje.',
  cannotBuy: 'Sklep tego nie sprzedaje.',
  unknownCoop: 'Nie ma takiego kurnika.',
  unknownCommand: 'Nieznane polecenie.',
  badCommand: 'Nieznane polecenie.',
};

const pluralRules = new Intl.PluralRules('pl-PL');
/** Polska odmiana: plural(5, 'jajko', 'jajka', 'jajek') → 'jajek'. */
export function plural(n, one, few, many) {
  if (n === 1) return one;
  const r = pluralRules.select(n);
  return r === 'few' ? few : many;
}

export const nEggs = (n) => `${n} ${plural(n, 'jajko', 'jajka', 'jajek')}`;
export const nBags = (n) => `${n} ${plural(n, 'worek', 'worki', 'worków')}`;
export const nHens = (n) => `${n} ${plural(n, 'kura', 'kury', 'kur')}`;
export const nDays = (n) => `${n} ${plural(n, 'dzień', 'dni', 'dni')}`;
export const nPortions = (n) => `${n} ${plural(n, 'porcja', 'porcje', 'porcji')}`;

const money = new Intl.NumberFormat('pl-PL', { style: 'currency', currency: 'PLN' });
export const zl = (v) => money.format(v);

export const VARIANT_NAMES = {
  white: 'biała',
  brown: 'brązowa',
  speckled: 'nakrapiana',
  ginger: 'ruda',
  black: 'czarna',
};

export const VARIANT_COLORS = {
  white: '#faf4e8',
  brown: '#b5683a',
  speckled: '#b8b2a8',
  ginger: '#e39a4e',
  black: '#4a4550',
};

export const HOUSE_NAMES = [
  'Dom Kowalskich', 'Dom pani Grażyny', 'Dom Nowaków', 'Dom sołtysa', 'Dom Wiśniewskich',
  'Dom pana Zdzisia', 'Dom Wójcików', 'Dom Kamińskich', 'Dom babci Leokadii', 'Dom Zielińskich',
];

export const VILLAGER_NAMES = ['Pani Krysia', 'Pan Zdzisio', 'Babcia Jadzia', 'Pan Mietek', 'Pani Bożenka', 'Sołtys Rysiek', 'Pani Halina'];

export const SHOP_GREETINGS = [
  'Dzień dobry, sąsiedzie! Co dziś podać?',
  'O, gospodarz! Jajka świeże? Biorę wszystkie!',
  'Pasza dziś pachnie wyjątkowo. Kury będą zachwycone.',
  'Słyszałam, że pana kury to najlepsze nioski we wsi!',
  'Tylko proszę nie mówić sołtysowi, że dałam dobrą cenę.',
];

export const FLAVOR = {
  church: 'Kościółek św. Izydora – patrona rolników. Dzwon słychać aż za stawem.',
  well: 'Studnia. Woda zimna jak lód – najlepsza w całej gminie.',
  shrine: 'Przydrożna kapliczka. Ktoś zawsze przynosi świeże kwiatki.',
  pond: 'Staw. Podobno mieszka tu karp wielki jak prosiak.',
  playerHouse: 'Twój dom. Skromny, ale przytulny.',
};

export const HEN_CLUCKS = ['Ko ko ko!', 'Kooo-ko!', 'Ko-ko-dak!', 'Ko?', 'Ko ko… ko!'];
