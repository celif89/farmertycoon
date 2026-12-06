// Wszystkie teksty interfejsu w jednym miejscu (łatwo poprawić lub przetłumaczyć).

export const ERRORS = {
  nestEmpty: 'W gnieździe nie ma jajek.',
  shopLimit: 'Krysia ma już dość jajek na dziś. Spróbuj jutro albo na targu!',
  locked: 'To jeszcze zablokowane – odblokuj w Rozwoju gospodarstwa (🌳) albo zdobądź wyższy poziom.',
  unknownRung: 'Nie ma takiego szczebla rozwoju.',
  rungOwned: 'Ten szczebel już masz.',
  rungLocked: 'Najpierw kup poprzedni szczebel tej gałęzi.',
  rungRequires: 'Nie spełniasz warunku tego szczebla (zobacz opis).',
  noDevPoints: 'Brak punktów rozwoju – każdy nowy poziom daje jeden.',
  marketClosed: 'Targ jest teraz zamknięty (środa i sobota, 6:00–13:00).',
  stallEmpty: 'Na straganie nic nie leży.',
  badPrice: 'Nieprawidłowa cena.',
  roosterExists: 'W tym kurniku jest już kogut.',
  unknownAnimal: 'Nie ma takiego zwierzęcia.',
  animalBusy: 'To zwierzę jest teraz zajęte.',
  alreadyOwned: 'Już to masz.',
  unknownDevice: 'Nie ma takiego urządzenia.',
  wrongPlace: 'To urządzenie nie pasuje do tego miejsca.',
  nothingToDo: 'Wszystko obrobione – nie ma nic do zrobienia.',
  unknownTask: 'Nie ma takiego zadania.',
  unknownPlace: 'Nie ma takiego miejsca.',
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
  notEnoughItems: 'Nie masz tyle towaru.',
  notEnoughCash: 'Brakuje pieniędzy.',
  coopFull: 'Kurnik jest pełny – nie zmieści się więcej kur.',
  badQty: 'Nieprawidłowa ilość.',
  cannotSell: 'Sklep tego nie skupuje.',
  cannotBuy: 'Sklep tego nie sprzedaje.',
  unknownCoop: 'Nie ma takiego kurnika.',
  unknownCommand: 'Nieznane polecenie.',
  badCommand: 'Nieznane polecenie.',
  waterFull: 'Poidło jest pełne.',
  alreadyClean: 'Kurnik jest czysty – nie trzeba sprzątać.',
  noRoomForChicks: 'Brak miejsca dla piskląt – gdy dorosną, nie zmieszczą się w kurniku. Rozbuduj kurnik albo sprzedaj kilka kur.',
  notYourPlot: 'To nie twoja działka.',
  outsidePlot: 'Budynek musi stać w całości na twojej działce.',
  noSpace: 'Za mało miejsca – coś tu już stoi.',
  plotTaken: 'Ta działka ma już właściciela.',
  plotInAuction: 'Ta działka idzie na licytację – złóż ofertę.',
  noAuction: 'Teraz nie ma licytacji tej działki.',
  bidTooLow: 'Za niska oferta.',
  noHelpers: 'Nikt we wsi nie szuka teraz pracy.',
  noHelper: 'Nie masz pomocnika.',
  unknownOrder: 'To zamówienie już nieaktualne.',
  orderTaken: 'Ktoś już przyjął to zamówienie.',
  tooManyOrders: 'Masz już za dużo przyjętych zamówień – najpierw zrealizuj te.',
  orderNotForYou: 'To zamówienie nie jest dla ciebie.',
  noCollector: 'Kolekcjoner już odjechał.',
  offerGone: 'Ktoś był szybszy – tej oferty już nie ma.',
  collectorNotInterested: 'Kolekcjonera nie interesują zwykłe kury.',
  // etap 4: pole, łąka, obora, chlewik, maszyny, pomocnicy
  maxLevelBuilding: 'Ten budynek ma już najwyższy poziom.',
  noTool: 'Brakuje narzędzia do ciągnika (pług, siewnik, przyczepa, opryskiwacz…) – kupisz je w miasteczku.',
  noCombine: 'Do żniw maszynowych potrzebny kombajn – możesz go wynająć na jutro.',
  noManure: 'Nie masz obornika – posprzątaj oborę albo chlewik.',
  noFertilizer: 'Nie masz nawozu – kupisz go w miasteczku albo u Krysi.',
  noFuel: 'Brak paliwa do ciągnika – kup je w miasteczku.',
  orderInProgress: 'To zamówienie realizuje się samo (dostawy co rano albo praca w polu).',
  notMilkingTime: 'Krowy doi się rano (5–10) i wieczorem (16–21).',
  nothingToMilk: 'Teraz nie ma kogo doić – krowy już wydojone albo zasuszone.',
  unknownBed: 'Najpierw zaznacz zagony.',
  bedHasCrop: 'Na tym zagonie coś rośnie.',
  needPlow: 'Najpierw zaoraj zagon.',
  unknownCrop: 'Nieznana roślina.',
  wrongSeason: 'To nie pora na siew tej rośliny.',
  fertileEnough: 'Ziemia jest już żyzna – nawożenie nic nie da.',
  noWeeds: 'Prawie nie ma chwastów.',
  notReady: 'Jeszcze nie dojrzało.',
  bedBusy: 'Na tym zagonie trwa już praca.',
  frozenGround: 'Zimą ziemia jest zamarznięta – w polu nic nie zrobisz.',
  noTractor: 'Potrzebny ciągnik.',
  unknownTask: 'Tej pracy już nie ma w kolejce.',
  homeNoMeadow: 'Na siedlisku nie zrobisz łąki – kup osobną działkę.',
  alreadyMeadow: 'Tu już jest łąka.',
  notMeadow: 'To nie jest łąka.',
  notMowSeason: 'Siano kosi się latem.',
  mownEnough: 'W tym roku łąka była już koszona dwa razy.',
  grassTooShort: 'Trawa jest jeszcze za niska na kośbę.',
  unknownBuilding: 'Nie ma takiego budynku.',
  noCowshed: 'Najpierw postaw oborę (Budowa, B).',
  noPigsty: 'Najpierw postaw chlewik (Budowa, B).',
  unknownBreed: 'Nieznana rasa.',
  shedFull: 'Budynek jest pełny – rozbuduj go albo postaw drugi.',
  bullExists: 'W tej oborze jest już byk.',
  townClosed: 'Miasteczko jest teraz zamknięte (7:00–17:00, w niedzielę nieczynne).',
  tooYoung: 'Za młode – warchlak musi jeszcze ssać matkę.',
  sameCoop: 'To zwierzę już tu mieszka.',
  badFeed: 'To zwierzę tego nie je.',
  troughFull: 'Żłób jest pełny.',
  // etap 5: ogródek, króliki, świnka, pasieka, sad, stoisko, scenariusze
  scenarioRule: 'W tym scenariuszu ta gałąź jest niedostępna.',
  noDebt: 'Nie masz długu do spłaty.',
  gardenFull: 'Ogródek jest pełny – więcej grządek da szczebel „Szklarnia foliowa”.',
  handOnly: 'Grządkę uprawia się tylko ręcznie.',
  fieldOnlyCrop: 'Tę roślinę sieje się na zagonie w polu, nie na grządce.',
  gardenOnly: 'Konewką podlewa się tylko grządki.',
  wetEnough: 'Ziemia jest wystarczająco mokra.',
  notInspectSeason: 'Zimą ula się nie otwiera – pszczoły trzymają ciepło w kłębie.',
  alreadyInspected: 'Ten ul był już dziś przeglądany.',
  beeWaterFull: 'Poidło jest pełne.',
  noHutch: 'Najpierw postaw klatki dla królików (Budowa, B).',
  breederNotInterested: 'Hodowca nie chce tego królika – sprzedaj go w skupie.',
  useSellRabbits: 'Króliki sprzedajesz w oknie klatek.',
  noScraps: 'Dziś nie ma już resztek od sąsiadów.',
  tooManyHives: 'Więcej uli zmieści dopiero większa pasieka.',
  noEmptyHive: 'Nie ma wolnego ula – postaw ul (Budowa, B).',
  noHives: 'Nie masz jeszcze pszczół.',
  unknownHive: 'Nie ma takiego ula.',
  noBeeSuit: 'Bez stroju pszczelarskiego ani rusz – kup go w sklepie u Krysi.',
  noHoney: 'W ulach nie ma jeszcze miodu do odebrania.',
  noJars: 'Brakuje słoików – kup je w sklepie.',
  notHoneySeason: 'Miód odbiera się od wiosny do jesieni – zimą pszczoły śpią.',
  notFeedingSeason: 'Pszczoły dokarmia się syropem jesienią i zimą.',
  storesFull: 'Pszczoły mają pełne zapasy.',
  noSwarm: 'Nie ma roju do złapania.',
  notPlantingSeason: 'Drzewa sadzi się wiosną albo jesienią.',
  notPruneSeason: 'Drzewa przycina się zimą albo wczesną wiosną.',
  nothingToPrune: 'Nie ma drzew do przycięcia.',
  noStand: 'Najpierw postaw stoisko przy drodze (Budowa, B).',
  standFull: 'Stoisko jest pełne.',
  noSlugPellets: 'Brak granulatu na ślimaki – kup go w sklepie.',
  waterFull: 'Poidło jest pełne.',
  alreadyClean: 'Tu jest czysto.',
  cannotBreed: 'Tego zwierzęcia nie można pokryć.',
  alreadyPregnant: 'Jest już cielna / prośna.',
  noRoomForYoung: 'Brak miejsca na młode – zrób miejsce (sprzedaj albo przenieś zwierzęta) albo rozbuduj budynek.',
  holdingEmpty: 'Tymczasowy kojec jest pusty.',
  notSick: 'To zwierzę jest zdrowe.',
  noMill: 'Potrzebny śrutownik (miasteczko).',
  noGrain: 'Brak zboża do zmielenia.',
  tractorBroken: 'Ciągnik jest zepsuty – najpierw naprawa.',
  notBroken: 'Ciągnik jest sprawny.',
  nothingToHarvest: 'Nie ma dojrzałego zboża do skoszenia.',
  alreadyOrdered: 'Już zamówione.',
  tooManyHelpers: 'Więcej pomocników przyjmiesz na wyższym poziomie.',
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

/** Nazwa rasy (z breeds.json). */
export function breedName(data, breed) {
  return data.breeds.breeds[breed]?.name ?? 'kura';
}

/** Rzadkość rasy: { id, name, color, rank }. */
export function rarityInfo(data, breed) {
  const r = data.breeds.breeds[breed]?.rarity ?? 'common';
  return data.breeds.rarities.find((x) => x.id === r);
}

/** Opis zwierzęcia: „Zielononóżka kuropatwiana (kogut)”. */
export function animalKind(data, a) {
  if (a.stage === 'chick') return `pisklę – ${breedName(data, a.breed).toLowerCase()}`;
  return a.sex === 'rooster' ? `${breedName(data, a.breed)} (kogut)` : breedName(data, a.breed);
}

/** Kolor kropki przy zwierzęciu. */
export function animalColor(data, a) {
  if (a.stage === 'chick') return '#f7d34a';
  const b = data.breeds.breeds[a.breed];
  return (a.sex === 'rooster' ? b?.rooster?.body : b?.hen?.body) ?? '#c4592e';
}

export const ORIGIN_NAMES = { start: 'od początku gry', shop: 'kupiona u Krysi', hatch: 'wykluta w gospodarstwie', collector: 'od kolekcjonera', migrated: 'z dawnego stada' };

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

/** Wiek zwierzęcia po ludzku (rok gry = 4 pory po 10 dni). */
export function ageText(days, perSeason = 10) {
  const perYear = perSeason * 4;
  const years = Math.floor(days / perYear);
  const seasons = Math.floor((days % perYear) / perSeason);
  if (years === 0) return nDays(days);
  return `${years} ${plural(years, 'rok', 'lata', 'lat')}${seasons ? ` ${seasons} ${plural(seasons, 'pora', 'pory', 'pór')}` : ''}`;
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
