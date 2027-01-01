class_name UITexts
extends RefCounted
## Wszystkie teksty interfejsu w jednym miejscu (odpowiednik src/ui/texts.js + farmText.js + branchText.js).
## Kody błędów symulacji → polskie zdania (test: tests/ui/test_ui_texts.gd – każdy kod z godot/sim ma tekst).

const ERRORS := {
	"unknownRecipe": "W tym warsztacie nie zrobisz tego wyrobu.",
	"recipeLocked": "Ten przepis wymaga rozbudowy warsztatu.",
	"slotBusy": "Wszystkie stanowiska są zajęte. Poczekaj, aż coś będzie gotowe.",
	"noIngredients": "Brakuje składników na tę robotę.",
	"nothingReady": "Jeszcze nic nie jest gotowe.",
	"leagueClosed": "Gmina jeszcze nie ogłosiła plebiscytu.",
	"alreadyJoined": "Gospodarstwo jest już zgłoszone.",
	"managerClosed": "Na zarządcę jeszcze za wcześnie.",
	"unknownManager": "Ta osoba nie szuka teraz pracy.",
	"alreadyManager": "Ta osoba już u ciebie pracuje.",
	"noManager": "Nie masz jeszcze zarządcy.",
	"agroClosed": "AGROMAX jeszcze nie walczy o klientów.",
	"agroWait": "Na to jeszcze za wcześnie. Niech ludzie zdążą zgłodnieć.",
	"agroPosted": "Plakaty już tu wiszą.",
	"needMade": "Za mało własnych wyrobów w spiżarni. Zrobisz je w warsztacie (🍲).",
	"regionClosed": "Do sąsiednich wsi pojedziesz od 2. poziomu.",
	"unknownVillage": "Nie ma takiej wsi w okolicy.",
	"noVehicle": "Nie masz takiego pojazdu.",
	"vehicleBusy": "Ten pojazd jest teraz w drodze. Poczekaj, aż wróci.",
	"regionNight": "O tej porze nikt nie kupuje. Wyjazdy od 5:00 do 17:00.",
	"noStorageRoom": "Tyle nie zmieści się w twoich magazynach.",
	"tripEmpty": "Pojazd jest pusty – zapakuj coś na sprzedaż albo wybierz zakupy.",
	"tripTooHeavy": "Za ciężko! Zdejmij trochę towaru albo weź większy pojazd.",
	"bankClosed": "Bank zaprasza od 4. poziomu.",
	"hasAccount": "Masz już konto w banku.",
	"noAccount": "Najpierw załóż konto w banku.",
	"hasLoan": "Najpierw oddaj kredyt, który już masz.",
	"badAmount": "Podaj kwotę, którą bank może obsłużyć.",
	"noLoan": "Nie masz teraz kredytu.",
	"loanTooBig": "Tyle bank ci jeszcze nie pożyczy.",
	"noBill": "Nie ma teraz na co wpłacać.",
	"noOffer": "Tej propozycji już nie ma.",
	"noContract": "Nie masz umowy z tą wsią.",
	"contractActive": "Z tą wsią masz już umowę. Najpierw dokończ tamtą.",
	"routeEmpty": "Wybierz dni i co najmniej jeden towar na stały kurs.",
	"noTalk": "Teraz nikt nie czeka na rozmowę.",
	"needChoice": "Najpierw wybierz odpowiedź.",
	"nestEmpty": "W gnieździe nie ma jajek.",
	"shopLimit": "Krysia ma już dość jajek na dziś. Spróbuj jutro albo na targu!",
	"locked": "To jeszcze zablokowane – odblokuj w Rozwoju gospodarstwa (🌳) albo zdobądź wyższy poziom.",
	"unknownRung": "Nie ma takiego szczebla rozwoju.",
	"rungOwned": "Ten szczebel już masz.",
	"rungLocked": "Najpierw kup poprzedni szczebel tej gałęzi.",
	"rungRequires": "Nie spełniasz warunku tego szczebla (zobacz opis).",
	"noDevPoints": "Brak punktów rozwoju – każdy nowy poziom daje jeden.",
	"marketClosed": "Targ jest teraz zamknięty (środa i sobota, 6:00–13:00).",
	"stallEmpty": "Na straganie nic nie leży.",
	"badPrice": "Nieprawidłowa cena.",
	"roosterExists": "W tym kurniku jest już kogut.",
	"unknownAnimal": "Nie ma takiego zwierzęcia.",
	"unknownObject": "Tego już tu nie ma.",
	"bedInGreenhouse": "Ta grządka należy do szklarni – przestaw albo usuń całą szklarnię.",
	"broodInside": "W środku kwoka siedzi na jajkach. Poczekaj, aż wyklują się pisklęta.",
	"incubatorRunning": "W inkubatorze są jajka, a to jedyny kurnik. Poczekaj na wylęg.",
	"storeInUse": "Zapasy z tego budynku nie zmieszczą się nigdzie indziej. Najpierw sprzedaj albo zużyj część.",
	"animalBusy": "To zwierzę jest teraz zajęte.",
	"alreadyOwned": "Już to masz.",
	"unknownDevice": "Nie ma takiego urządzenia.",
	"wrongPlace": "To urządzenie nie pasuje do tego miejsca.",
	"nothingToDo": "Wszystko obrobione – nie ma nic do zrobienia.",
	"unknownTask": "Tej pracy już nie ma w kolejce.",
	"unknownPlace": "Nie ma takiego miejsca.",
	"noCandler": "Potrzebny owoskop (sklep, od poziomu 3).",
	"noIncubator": "Potrzebny inkubator (sklep, od poziomu 6).",
	"incubatorFull": "Inkubator jest pełny.",
	"noFertileEggs": "Brak zapłodnionych jajek do wylęgu.",
	"noBroodyHen": "Nie ma wolnej kury, która mogłaby wysiadywać.",
	"henBusy": "Ta kura już wysiaduje jajka.",
	"maxLevel": "Kurnik ma już najwyższy poziom.",
	"badSlot": "Tu nie można budować.",
	"slotTaken": "To miejsce jest zajęte.",
	"skillOwned": "Tę umiejętność już masz.",
	"noSkillPoints": "Brak punktów umiejętności – zdobądź kolejny poziom.",
	"skillLocked": "Najpierw wykup umiejętność niżej w drzewku.",
	"unknownSkill": "Nieznana umiejętność.",
	"unknownEvent": "To zdarzenie już minęło.",
	"notYourEvent": "To nie twoje zdarzenie.",
	"badChoice": "Nie można tak zdecydować.",
	"bankrupt": "Gospodarstwo zbankrutowało.",
	"onlyEasier": "W trakcie gry można tylko obniżyć poziom trudności.",
	"notAllowed": "Niedozwolone.",
	"unknownFarm": "Nieznane gospodarstwo.",
	"feederFull": "Karmnik jest pełny – kury mają co jeść.",
	"noFeed": "Nie masz worków paszy. Kup je w sklepie.",
	"notEnoughItems": "Nie masz tyle towaru.",
	"notEnoughCash": "Brakuje pieniędzy.",
	"coopFull": "Kurnik jest pełny – nie zmieści się więcej kur.",
	"badQty": "Nieprawidłowa ilość.",
	"cannotSell": "Sklep tego nie skupuje.",
	"cannotBuy": "Sklep tego nie sprzedaje.",
	"unknownCoop": "Nie ma takiego kurnika.",
	"unknownCommand": "Nieznane polecenie.",
	"badCommand": "Nieznane polecenie.",
	"waterFull": "Poidło jest pełne.",
	"alreadyClean": "Tu jest czysto.",
	"noRoomForChicks": "Brak miejsca dla piskląt – gdy dorosną, nie zmieszczą się w kurniku. Rozbuduj kurnik albo sprzedaj kilka kur.",
	"notYourPlot": "To nie twoja działka.",
	"outsidePlot": "Budynek musi stać w całości na twojej działce.",
	"noSpace": "Za mało miejsca – coś tu już stoi.",
	"plotTaken": "Ta działka ma już właściciela.",
	"plotInAuction": "Ta działka idzie na licytację – złóż ofertę.",
	"noAuction": "Teraz nie ma licytacji tej działki.",
	"bidTooLow": "Za niska oferta.",
	"noHelpers": "Nikt we wsi nie szuka teraz pracy.",
	"noHelper": "Nie masz pomocnika.",
	"unknownOrder": "To zamówienie już nieaktualne.",
	"orderTaken": "Ktoś już przyjął to zamówienie.",
	"tooManyOrders": "Masz już za dużo przyjętych zamówień – najpierw zrealizuj te.",
	"orderNotForYou": "To zamówienie nie jest dla ciebie.",
	"noCollector": "Kolekcjoner już odjechał.",
	"offerGone": "Ktoś był szybszy – tej oferty już nie ma.",
	"collectorNotInterested": "Kolekcjonera nie interesują zwykłe kury.",
	"maxLevelBuilding": "Ten budynek ma już najwyższy poziom.",
	"noTool": "Brakuje narzędzia do ciągnika (pług, siewnik, przyczepa, opryskiwacz…) – kupisz je w miasteczku.",
	"noCombine": "Do żniw maszynowych potrzebny kombajn – możesz go wynająć na jutro.",
	"noManure": "Nie masz obornika – posprzątaj oborę albo chlewik.",
	"noFertilizer": "Nie masz nawozu – kupisz go w miasteczku albo u Krysi.",
	"noFuel": "Brak paliwa do ciągnika – kup je w miasteczku.",
	"orderInProgress": "To zamówienie realizuje się samo (dostawy co rano albo praca w polu).",
	"notMilkingTime": "Krowy doi się rano (5–10) i wieczorem (16–21).",
	"nothingToMilk": "Teraz nie ma kogo doić – krowy już wydojone albo zasuszone.",
	"unknownBed": "Najpierw zaznacz zagony.",
	"bedHasCrop": "Na tym zagonie coś rośnie.",
	"needPlow": "Najpierw zaoraj zagon.",
	"unknownCrop": "Nieznana roślina.",
	"wrongSeason": "To nie pora na siew tej rośliny.",
	"fertileEnough": "Ziemia jest już żyzna – nawożenie nic nie da.",
	"noWeeds": "Prawie nie ma chwastów.",
	"notReady": "Jeszcze nie dojrzało.",
	"bedBusy": "Na tym zagonie trwa już praca.",
	"frozenGround": "Zimą ziemia jest zamarznięta – w polu nic nie zrobisz.",
	"noTractor": "Potrzebny ciągnik.",
	"homeNoMeadow": "Na siedlisku nie zrobisz łąki – kup osobną działkę.",
	"alreadyMeadow": "Tu już jest łąka.",
	"notMeadow": "To nie jest łąka.",
	"notMowSeason": "Siano kosi się latem.",
	"mownEnough": "W tym roku łąka była już koszona dwa razy.",
	"grassTooShort": "Trawa jest jeszcze za niska na kośbę.",
	"unknownBuilding": "Nie ma takiego budynku.",
	"noCowshed": "Najpierw postaw oborę (Budowa, B).",
	"noPigsty": "Najpierw postaw chlewik (Budowa, B).",
	"unknownBreed": "Nieznana rasa.",
	"shedFull": "Budynek jest pełny – rozbuduj go albo postaw drugi.",
	"bullExists": "W tej oborze jest już byk.",
	"townClosed": "Miasteczko jest teraz zamknięte (7:00–17:00, w niedzielę nieczynne).",
	"tooYoung": "Za młode – warchlak musi jeszcze ssać matkę.",
	"sameCoop": "To zwierzę już tu mieszka.",
	"badFeed": "To zwierzę tego nie je.",
	"troughFull": "Żłób jest pełny.",
	"scenarioRule": "W tym scenariuszu ta gałąź jest niedostępna.",
	"noDebt": "Nie masz długu do spłaty.",
	"gardenFull": "Ogródek jest pełny – więcej grządek da szczebel „Szklarnia foliowa”.",
	"handOnly": "Grządkę uprawia się tylko ręcznie.",
	"fieldOnlyCrop": "Tę roślinę sieje się na zagonie w polu, nie na grządce.",
	"gardenOnly": "Konewką podlewa się tylko grządki.",
	"wetEnough": "Ziemia jest wystarczająco mokra.",
	"notInspectSeason": "Zimą ula się nie otwiera – pszczoły trzymają ciepło w kłębie.",
	"alreadyInspected": "Ten ul był już dziś przeglądany.",
	"beeWaterFull": "Poidło jest pełne.",
	"noHutch": "Najpierw postaw klatki dla królików (Budowa, B).",
	"breederNotInterested": "Hodowca nie chce tego królika – sprzedaj go w skupie.",
	"useSellRabbits": "Króliki sprzedajesz w oknie klatek.",
	"noScraps": "Dziś nie ma już resztek od sąsiadów.",
	"tooManyHives": "Więcej uli zmieści dopiero większa pasieka.",
	"noEmptyHive": "Nie ma wolnego ula – postaw ul (Budowa, B).",
	"noHives": "Nie masz jeszcze pszczół.",
	"unknownHive": "Nie ma takiego ula.",
	"noBeeSuit": "Bez stroju pszczelarskiego ani rusz – kup go w sklepie u Krysi.",
	"noHoney": "W ulach nie ma jeszcze miodu do odebrania.",
	"noJars": "Brakuje słoików – kup je w sklepie.",
	"notHoneySeason": "Miód odbiera się od wiosny do jesieni – zimą pszczoły śpią.",
	"notFeedingSeason": "Pszczoły dokarmia się syropem jesienią i zimą.",
	"storesFull": "Pszczoły mają pełne zapasy.",
	"noSwarm": "Nie ma roju do złapania.",
	"notPlantingSeason": "Drzewa sadzi się wiosną albo jesienią.",
	"notPruneSeason": "Drzewa przycina się zimą albo wczesną wiosną.",
	"nothingToPrune": "Nie ma drzew do przycięcia.",
	"noStand": "Najpierw postaw stoisko przy drodze (Budowa, B).",
	"standFull": "Stoisko jest pełne.",
	"noSlugPellets": "Brak granulatu na ślimaki – kup go w sklepie.",
	"cannotBreed": "Tego zwierzęcia nie można pokryć.",
	"alreadyPregnant": "Jest już cielna / prośna.",
	"noRoomForYoung": "Brak miejsca na młode – zrób miejsce (sprzedaj albo przenieś zwierzęta) albo rozbuduj budynek.",
	"holdingEmpty": "Tymczasowy kojec jest pusty.",
	"notSick": "To zwierzę jest zdrowe.",
	"noMill": "Potrzebny śrutownik (miasteczko).",
	"noGrain": "Brak zboża do zmielenia.",
	"tractorBroken": "Ciągnik jest zepsuty – najpierw naprawa.",
	"notBroken": "Ciągnik jest sprawny.",
	"nothingToHarvest": "Nie ma dojrzałego zboża do skoszenia.",
	"alreadyOrdered": "Już zamówione.",
	"tooManyHelpers": "Więcej pomocników przyjmiesz na wyższym poziomie.",
	# Godot: polecenie bez wczytanej gry
	"noGame": "Najpierw zacznij albo wczytaj grę.",
}


## Tekst błędu dla gracza (nieznany kod – sam kod).
static func error_text(code: Variant) -> String:
	var k := str(code)
	return ERRORS.get(k, k)


# ---------- liczby i odmiana ----------

## Polska odmiana: plural(5, "jajko", "jajka", "jajek") → "jajek" (jak Intl.PluralRules('pl-PL')).
static func plural(n: float, one: String, few: String, many: String) -> String:
	if n == 1.0:
		return one
	if n != floorf(n):
		return many
	var i := absi(int(n))
	var r10 := i % 10
	var r100 := i % 100
	if r10 >= 2 and r10 <= 4 and (r100 < 12 or r100 > 14):
		return few
	return many


static func num(n: float) -> String:
	return J.str(n)


## Liczba z najwyżej jednym miejscem po przecinku, po polsku: 12,5.
static func dec(n: Variant) -> String:
	return J.str(J.round(float(n) * 10.0) / 10.0).replace(".", ",")


static func n_eggs(n: float) -> String:
	return "%s %s" % [J.str(n), plural(n, "jajko", "jajka", "jajek")]


static func n_bags(n: float) -> String:
	return "%s %s" % [J.str(n), plural(n, "worek", "worki", "worków")]


static func n_hens(n: float) -> String:
	return "%s %s" % [J.str(n), plural(n, "kura", "kury", "kur")]


static func n_days(n: float) -> String:
	return "%s %s" % [J.str(n), plural(n, "dzień", "dni", "dni")]


## Termin: „dziś”, „jutro”, „za 3 dni” (left – ile dni zostało).
static func due_text(left: float) -> String:
	return "dziś" if left <= 0.0 else ("jutro" if left <= 1.0 else "za %s" % n_days(left))


## Postęp celu z zeszytu (Story.goal_progress).
static func goal_text(g: Dictionary) -> String:
	match g.type:
		"sell":
			return "%s z %s" % [zl(g.value), zl(g.target)]
		"bill":
			return "%s z %s" % [zl(g.value), zl(g.target)]
		"sellMade":
			return "%s z %s" % [zl(g.value), zl(g.target)]
		"make", "makeKinds":
			return "%s: %d z %d" % ["Sztuk" if g.type == "make" else "Różnych wyrobów", int(g.value), int(g.target)]
		"contractAny":
			return "Umowy: %d z %d" % [int(g.value), int(g.target)]
		"leaguePoints":
			return "%s z %s pkt" % [dec(g.value), num(g.target)]
		"leagueWin":
			return "Wygrane przeglądy: %d z %d" % [int(g.value), int(g.target)]
		"managerDays":
			return "Dni pracy: %d z %d" % [int(g.value), int(g.target)]
		"glorySteps":
			return "Kroki: %d z %d" % [int(g.value), int(g.target)]
		"agroOwn":
			return "Wsie po naszej stronie: %d z %d" % [int(g.value), int(g.target)]
		"agroStop":
			return "Pustych autobusów: %d z %d" % [int(g.value), int(g.target)]
		"agroTasting":
			return "Degustacje: %d z %d" % [int(g.value), int(g.target)]
		"tour":
			return "Wsie: %d z %d" % [int(g.value), int(g.target)]
		"trust":
			return "Zaufanie: %d z %d" % [floori(g.value), int(g.target)]
		"trustAll":
			return "Ufają ci wsie: %d z %d" % [int(g.value), int(g.target)]
	return "Jeszcze nie" if g.value < g.target else "Zrobione"


## Nazwa rodzaju towaru („Jaja”) z ikoną – balance.json → trade.categories.
static func category_name(data: Dictionary, cat: String) -> String:
	for c in data.balance.trade.categories:
		if c.id == cat:
			return "%s %s" % [c.icon, str(c.name).to_lower()]
	return cat


static func n_portions(n: float) -> String:
	return "%s %s" % [J.str(n), plural(n, "porcja", "porcje", "porcji")]


## Kwota jak Intl.NumberFormat('pl-PL', PLN): „12,50 zł”, „12 345,00 zł”, „-3,20 zł”.
static func zl(v: Variant) -> String:
	var x: float = float(v) if v != null else 0.0
	var neg := x < 0.0
	var cents := int(J.round(absf(x) * 100.0))
	var whole := cents / 100
	var frac := cents % 100
	var s := str(whole)
	# grupowanie tysięcy (pl-PL: dopiero od 5 cyfr), twarda spacja
	if s.length() >= 5:
		var out := ""
		var cnt := 0
		for i in range(s.length() - 1, -1, -1):
			out = s[i] + out
			cnt += 1
			if cnt % 3 == 0 and i > 0:
				out = "\u00a0" + out
		s = out
	return "%s%s,%02d zł" % ["-" if neg and cents > 0 else "", s, frac]


## Kwota bez groszy, gdy okrągła („12 zł”), inaczej z groszami – do krótkich miejsc (HUD na wąskim ekranie).
static func zl_short(v: Variant) -> String:
	var x: float = float(v) if v != null else 0.0
	if absf(x - J.round(x)) < 0.005 and absf(x) >= 1000.0:
		return "%s zł" % J.str(J.round(x))
	return zl(x)


static func pct(v: float) -> String:
	return "%d%%" % int(J.round(clampf(v, 0.0, 1.0) * 100.0))


static func kg(v: float) -> String:
	return "%s kg" % J.str(J.round(v * 10.0) / 10.0)


static func pad2(n: float) -> String:
	return J.pad_start(J.str(n), 2, "0")


# ---------- kury i rasy ----------

static func breed_name(data: Dictionary, breed: Variant) -> String:
	var b: Variant = data.breeds.breeds.get(str(breed)) if breed != null else null
	return b.name if b != null else "kura"


## Rzadkość rasy: {id, name, color, rank}.
static func rarity_info(data: Dictionary, breed: Variant) -> Dictionary:
	var b: Variant = data.breeds.breeds.get(str(breed)) if breed != null else null
	var r: String = b.get("rarity", "common") if b != null else "common"
	for x in data.breeds.rarities:
		if x.id == r:
			return x
	return {"id": "common", "name": "zwykła", "color": "#ccc", "rank": 0.0}


## „Zielononóżka kuropatwiana (kogut)”, „pisklę – …”.
static func animal_kind(data: Dictionary, a: Dictionary) -> String:
	if a.get("stage") == "chick":
		return "pisklę – %s" % breed_name(data, a.get("breed")).to_lower()
	return ("%s (kogut)" % breed_name(data, a.get("breed"))) if a.get("sex") == "rooster" else breed_name(data, a.get("breed"))


## Kolor kropki przy zwierzęciu.
static func animal_color(data: Dictionary, a: Dictionary) -> Color:
	if a.get("stage") == "chick":
		return Color("#f7d34a")
	var b: Variant = data.breeds.breeds.get(str(a.get("breed")))
	var key := "rooster" if a.get("sex") == "rooster" else "hen"
	if b != null and b.get(key) is Dictionary and b[key].has("body"):
		return Color(b[key].body)
	return Color("#c4592e")


## Stan kury po ludzku (coop.js → animalStatus): {text, cls: "good" | "warn" | "bad" | ""}.
static func animal_status(a: Dictionary, data: Dictionary, coop: Variant, minute: float) -> Dictionary:
	var daytime := GameTime.is_daytime_for_hens(minute, data)
	if a.get("activity") == "roof":
		return {"text": "⛪ na dachu kościoła!", "cls": "bad"}
	var brood: Variant = a.get("brood")
	if brood is Dictionary:
		var n: int = brood.get("eggs", []).size()
		return {"text": ("🥚 wysiaduje %s" % n_eggs(n)) if n > 0 else "🪺 kwoka – czeka na jajka", "cls": "good"}
	if Animals.is_hen_sad(a, data):
		return {"text": "😢 głodna od %s" % n_days(float(a.get("hungryDays", 0.0))), "cls": "bad"}
	if coop != null and Animals.is_coop_sick(coop, minute):
		return {"text": "🤒 chora", "cls": "warn"}
	if J.truthy(a.get("fedToday")):
		return {"text": "😊 %s" % ACTIVITY_NAMES.get(a.get("activity"), "najedzona"), "cls": "good"}
	if float(a.get("hungryDays", 0.0)) > 0.0:
		return {"text": "😟 głodna od %s" % n_days(float(a.hungryDays)), "cls": "warn"}
	if not daytime:
		return {"text": "💤 śpi", "cls": ""}
	if coop != null and float(coop.get("feeder", 0.0)) < 0.5:
		return {"text": "🍽️ czeka na paszę", "cls": "warn"}
	return {"text": "🙂 zaraz coś zje", "cls": ""}


const ORIGIN_NAMES := {"start": "od początku gry", "shop": "kupiona u Krysi", "hatch": "wykluta w gospodarstwie", "collector": "od kolekcjonera", "migrated": "z dawnego stada", "gift": "prezent od przyjaciół dziadka"}

const ACTIVITY_NAMES := {"out": "na wybiegu", "toNest": "idzie do gniazda", "nesting": "znosi jajko", "sleeping": "śpi w kurniku", "brooding": "wysiaduje jajka", "roof": "na dachu kościoła!"}

const SEASON_TIPS := {
	"spring": "Wiosna: kury niosą się najlepiej, a kwoki chętnie wysiadują.",
	"summer": "Lato: długi dzień, czasem festyn z konkursem.",
	"autumn": "Jesień: nieśność spada, warto przygotować się na zimę.",
	"winter": "Zima: kury niosą się słabiej i jedzą więcej, ale jajka są droższe.",
}


## Wiek zwierzęcia po ludzku (rok gry = 4 pory po daysPerSeason dni).
static func age_text(days: float, per_season: float = 10.0) -> String:
	var per_year := per_season * 4.0
	var years := floorf(days / per_year)
	var seasons := floorf(fmod(days, per_year) / per_season)
	if years == 0.0:
		return n_days(days)
	var s := "%s %s" % [J.str(years), plural(years, "rok", "lata", "lat")]
	if seasons > 0.0:
		s += " %s %s" % [J.str(seasons), plural(seasons, "pora", "pory", "pór")]
	return s


const HOUSE_NAMES := ["Dom Kowalskich", "Dom pani Grażyny", "Dom Nowaków", "Dom sołtysa", "Dom Wiśniewskich",
	"Dom pana Zdzisia", "Dom Wójcików", "Dom Kamińskich", "Dom babci Leokadii", "Dom Zielińskich"]

const VILLAGER_NAMES := ["Pani Krysia", "Pan Zdzisio", "Babcia Jadzia", "Pan Mietek", "Pani Bożenka", "Sołtys Rysiek", "Pani Halina"]

const SHOP_GREETINGS := [
	"Dzień dobry, sąsiedzie! Co dziś podać?",
	"O, gospodarz! Jajka świeże? Biorę wszystkie!",
	"Pasza dziś pachnie wyjątkowo. Kury będą zachwycone.",
	"Słyszałam, że pana kury to najlepsze nioski we wsi!",
	"Tylko proszę nie mówić sołtysowi, że dałam dobrą cenę.",
]

const FLAVOR := {
	"church": "Kościółek św. Izydora – patrona rolników. Dzwon słychać aż za stawem.",
	"well": "Studnia. Woda zimna jak lód – najlepsza w całej gminie.",
	"shrine": "Przydrożna kapliczka. Ktoś zawsze przynosi świeże kwiatki.",
	"pond": "Staw. Podobno mieszka tu karp wielki jak prosiak.",
	"playerHouse": "Twój dom. Skromny, ale przytulny.",
	"board": "Tablica ogłoszeń. Ranking gospodarstw i ploteczki. Kliknij, żeby zobaczyć.",
	"krysia": "Pani Krysia. Wie wszystko o wszystkich. Kliknij, żeby posłuchać plotek.",
	"market": "Targ we wsi. Czynny w środy i soboty od 6:00 do 13:00. Kliknij, żeby otworzyć.",
}

const HEN_CLUCKS := ["Ko ko ko!", "Kooo-ko!", "Ko-ko-dak!", "Ko?", "Ko ko… ko!"]


# ---------- pole, łąka, obora (farmText.js) ----------

const ACTION_NAMES := {"plow": "Orka", "sow": "Siew", "fertilize": "Nawożenie", "weed": "Pielenie", "harvest": "Zbiór", "mow": "Koszenie", "water": "Podlewanie"}
const ACTION_ICONS := {"plow": "🪓", "sow": "🌱", "fertilize": "💩", "weed": "🌿", "harvest": "🧺", "mow": "🌾", "water": "🚿"}
const SOIL_NAMES := {"grass": "darń (trzeba zaorać)", "plowed": "zaorany", "sown": "obsiany", "stubble": "ściernisko"}
const PHASE_NAMES := ["kiełki", "młode rośliny", "dojrzewa", "gotowe do zbioru!"]
const ROLE_NAMES := {"cow": "krowa", "bull": "byk", "calf": "cielę", "heifer": "jałówka", "fattener": "tucznik", "sow": "maciora", "piglet": "warchlak", "boar": "knur", "doe": "samica", "buck": "samiec", "kit": "młode"}
const BUILDING_ICONS := {"cowshed": "🐄", "pigsty": "🐖", "barn": "🛖", "granary": "🏛️", "cellar": "🚪",
	"hutch": "🐇", "pigPen": "🐷", "hive": "🐝", "beePavilion": "🏠", "greenhouse": "🫧", "roadStand": "🧺",
	"kitchen": "🍲", "bakery": "🥖", "dairyHouse": "🧀"}
const UNITS := {"wheat": "kg", "barley": "kg", "potato": "kg", "milk": "l", "fuel": "l", "hay": "bel", "straw": "bel", "silage": "kg",
	"cabbage": "szt.", "pumpkin": "szt.", "manure": "wozów", "fertilizer": "worków", "feed": "worków", "rabbitManure": "wiader", "wax": "kg",
	"apple": "kg", "pear": "kg", "plum": "kg", "cherry": "kg", "strawberry": "kg", "carrot": "kg", "rapeseed": "kg", "buckwheat": "kg"}


## Nazwa i ikona towaru z items.json: „🥚 Jajko”.
static func item_label(data: Dictionary, item: String) -> String:
	var d: Variant = data.items.get(item)
	return ("%s %s" % [d.get("icon", ""), d.get("name", item)]).strip_edges() if d is Dictionary else item


static func item_name(data: Dictionary, item: String) -> String:
	var d: Variant = data.items.get(item)
	return d.get("name", item) if d is Dictionary else item


static func item_icon(data: Dictionary, item: String) -> String:
	var d: Variant = data.items.get(item)
	return d.get("icon", "") if d is Dictionary else ""


static func unit_of(item: String) -> String:
	return UNITS.get(item, "szt.")


static func qty_text(item: String, qty: float) -> String:
	return "%s %s" % [J.str(J.round(qty * 10.0) / 10.0), unit_of(item)]


## Pogoda – ikona i nazwa (z gradem).
static func weather_text(data: Dictionary, w: Variant) -> String:
	if w == null:
		return "—"
	var def: Variant = data.weather.types.get(w.type)
	return "%s %s%s" % [def.icon if def != null else "❔", def.name if def != null else w.type, " + grad!" if J.truthy(w.get("hail")) else ""]


## Czas trwania: „40 min”, „5 godz.”, „1 dzień 2 godz.”.
static func minutes_text(m: float) -> String:
	if m < 60.0:
		return "%d min" % int(ceilf(m))
	var h := int(J.round(m / 60.0))
	var days := h / 24
	if days == 0:
		return "%d godz." % h
	return "%d %s%s" % [days, plural(float(days), "dzień", "dni", "dni"), " %d godz." % (h % 24) if h % 24 > 0 else ""]


## Godzina z ułamkiem → „9:30”.
static func clock_text(hour: float) -> String:
	var h := floorf(hour)
	var m := J.round((hour - h) * 60.0)
	return "%s:%s" % [J.str(h), pad2(m)]


## Ikona gatunku z farm.livestock.
static func species_icon(species: Variant) -> String:
	if species == "cow" or species == "bull" or species == "calf":
		return "🐄"
	if species == "rabbit":
		return "🐇"
	return "🐖"


# ---------- gałęzie etapu 5 (branchText.js) ----------

const RABBIT_ROLES := {"doe": "samica", "buck": "samiec", "kit": "młode"}

const BEE_SEASON_TIPS := {
	"spring": "Wiosna: rodziny rosną. Przeglądaj ule co kilka dni – świeży przegląd zmniejsza ryzyko rójki. Silna rodzina może się wyroić!",
	"summer": "Lato: czas miodobrania. Pilnuj poidła i szerszeni (zwężony wylotek pomaga).",
	"autumn": "Jesień: przygotowanie do zimy – dokarm słabe rodziny syropem (zapas na zimę ok. 10 kg) i zwęź wylotki przed myszami.",
	"winter": "Zima: pszczoły śpią w kłębie. Nie otwieraj uli. Słabe rodziny bez zapasów mogą się osypać – dokarm syropem.",
}


## Ikona i nazwa pory roku z balance.json.
static func season_of(data: Dictionary, id: String) -> Dictionary:
	for s in data.balance.time.seasons:
		if s.id == id:
			return s
	return {"icon": "", "name": id}


## Rodzaj cechy działki → {icon, name, desc} (worldgen.json → features.defs).
static func feature_info(data: Dictionary, type: Variant) -> Dictionary:
	var defs: Dictionary = data.get("worldgen", {}).get("features", {}).get("defs", {})
	var d: Variant = defs.get(str(type)) if type != null else null
	return {"icon": d.get("icon", "📍") if d != null else "📍", "name": d.get("name", str(type)) if d != null else (str(type) if type != null else "miejsce"),
		"desc": d.get("desc", "") if d != null else ""}


# ---------- zamówienia (hud.js → itemShort) ----------

const ITEM_SHORT := {"egg": "jaj.", "eggPremium": "jaj. rasowych", "eggGolden": "złotych jaj", "chick": "piskl.", "rooster": "kogut", "hen": "kura",
	"oldHen": "kura na rosół", "milk": "l mleka", "potato": "kg ziemn.", "cabbage": "kapust", "pumpkin": "dyń", "hay": "bel siana", "wheat": "kg pszen.",
	"barley": "kg jęczm.", "service:plow": "orka", "radish": "pęcz. rzodkiewki", "carrot": "kg marchwi", "lettuce": "sałat", "parsley": "pęcz. pietruszki",
	"strawberry": "kg truskawek", "apple": "kg jabłek", "pear": "kg gruszek", "plum": "kg śliwek", "cherry": "kg wiśni", "wax": "kg wosku",
	"rabbitManure": "wiad. obornika", "rabbit": "królik", "fattener": "tucznik", "honeyRapeseed": "sł. miodu rzepak.", "honeyLime": "sł. miodu lipowego",
	"honeyBuckwheat": "sł. miodu gryczan.", "honeyAcacia": "sł. miodu akacj.", "honeyMulti": "sł. miodu wielokw.", "honeyDew": "sł. miodu spadz."}


static func item_short(o: Dictionary) -> String:
	return ITEM_SHORT.get(str(o.get("item")), str(o.get("item")))


# ---------- BBCode ----------

## Tekst do RichTextLabel: zamienia [ i ] (żeby nazwy z gry nie psuły formatowania).
static func bb(s: Variant) -> String:
	return str(s).replace("[", "\u0001").replace("]", "[rb]").replace("\u0001", "[lb]") if s != null else ""
