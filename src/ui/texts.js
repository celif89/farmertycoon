// Wszystkie teksty interfejsu w jednym miejscu (łatwo poprawić lub przetłumaczyć).

export const ERRORS = {
  nestEmpty: 'W gnieździe nie ma jajek.',
  shopLimit: 'Krysia ma już dość jajek na dziś. Spróbuj jutro albo na targu!',
  locked: 'To jeszcze zablokowane – zdobądź wyższy poziom.',
  marketClosed: 'Targ jest teraz zamknięty (środa i sobota, 6:00–13:00).',
  stallEmpty: 'Na straganie nic nie leży.',
  badPrice: 'Nieprawidłowa cena.',
  roosterExists: 'W tym kurniku jest już kogut.',
  unknownAnimal: 'Nie ma takiego zwierzęcia.',
  animalBusy: 'To zwierzę jest teraz zajęte.',
  alreadyOwned: 'Już to masz.',
  noCandler: 'Potrzebny owoskop (sklep, od poziomu 3).',
  noIncubator: 'Potrzebny inkubator (sklep, od poziomu 6).',
  incubatorFull: 'Inkubator jest pełny.',
  noFertileEggs: 'Brak zapłodnionych jajek do wylęgu.',
  noBroodyHen: 'Nie ma wolnej kury, która mogłaby wysiadywać.',
  henBusy: 'Ta kura już wysiaduje jajka.',
  maxLevel: 'Kurnik ma już najwyższy poziom.',
  badSlot: 'Tu nie można budować.',
  slotTaken: 'To miejsce jest zajęte.',
  skillOwned: 'Tę umiejętność już masz.',
  noSkillPoints: 'Brak punktów umiejętności – zdobądź kolejny poziom.',
  skillLocked: 'Najpierw wykup umiejętność niżej w drzewku.',
  unknownSkill: 'Nieznana umiejętność.',
  unknownEvent: 'To zdarzenie już minęło.',
  notYourEvent: 'To nie twoje zdarzenie.',
  badChoice: 'Nie można tak zdecydować.',
  bankrupt: 'Gospodarstwo zbankrutowało.',
  onlyEasier: 'W trakcie gry można tylko obniżyć poziom trudności.',
  notAllowed: 'Niedozwolone.',
  unknownFarm: 'Nieznane gospodarstwo.',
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

export const ROOSTER_VARIANT_NAMES = { red: 'rudy', white: 'biały', black: 'czarny' };

/** Opis umaszczenia zwierzęcia. */
export function variantName(a) {
  if (a.stage === 'chick') return 'pisklę';
  return a.sex === 'rooster' ? ROOSTER_VARIANT_NAMES[a.variant] ?? 'kogut' : VARIANT_NAMES[a.variant] ?? '';
}

export const VARIANT_COLORS = {
  red: '#c4592e',
  white: '#faf4e8',
  brown: '#b5683a',
  speckled: '#b8b2a8',
  ginger: '#e39a4e',
  black: '#4a4550',
};

export const ACTIVITY_NAMES = {
  out: 'na wybiegu',
  toNest: 'idzie do gniazda',
  nesting: 'znosi jajko',
  sleeping: 'śpi w kurniku',
  brooding: 'wysiaduje jajka',
  roof: 'na dachu kościoła!',
};

export const SEASON_TIPS = {
  spring: 'Wiosna: kury niosą się najlepiej, a kwoki chętnie wysiadują.',
  summer: 'Lato: długi dzień, czasem festyn z konkursem.',
  autumn: 'Jesień: nieśność spada, warto przygotować się na zimę.',
  winter: 'Zima: kury niosą się słabiej i jedzą więcej, ale jajka są droższe.',
};

/** Wiek zwierzęcia po ludzku (rok gry = 28 dni). */
export function ageText(days) {
  const years = Math.floor(days / 28);
  const rest = days % 28;
  if (years === 0) return nDays(days);
  return `${years} ${plural(years, 'rok', 'lata', 'lat')}${rest ? ` ${Math.floor(rest / 7)} ${plural(Math.floor(rest / 7), 'pora', 'pory', 'pór')}` : ''}`;
}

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
  board: 'Tablica ogłoszeń. Ranking gospodarstw i ploteczki. Kliknij, żeby zobaczyć.',
  krysia: 'Pani Krysia. Wie wszystko o wszystkich. Kliknij, żeby posłuchać plotek.',
  market: 'Targ we wsi. Czynny w środy i soboty od 6:00 do 13:00. Kliknij, żeby otworzyć.',
};

export const HEN_CLUCKS = ['Ko ko ko!', 'Kooo-ko!', 'Ko-ko-dak!', 'Ko?', 'Ko ko… ko!'];
