extends RefCounted
## Krótkie wyjaśnienia pod „?” (nagłówek okna, Budowa, Rozwój): 2–3 zdania, jak to działa i co robić.
## Zasady: proste słowa, bez liczb z balansu (te pokazuje okno), formy neutralne. Nowe okno = nowe hasło albo wpis
## w WITHOUT (pilnuje tego test_help_tips.gd). Okna budynków mają hasło wg rodzaju budynku („hutch”, „cowshed”…).

const TEXTS := {
	# ---- kury ----
	"coop": "Kury znoszą jajka w gnieździe, głównie rano. Zbieraj je codziennie i pilnuj paszy, wody oraz czystości, bo głodne i brudne kury niosą się gorzej. Żeby wykluły się pisklęta, w kurniku musi mieszkać kogut.",
	"hen": "Tu jest historia jednej kury: rodzice, pisklęta i najlepszy tydzień. Kura rasowa z kogutem tej samej rasy daje największą szansę na rzadkie pisklę.",
	# ---- budynki ze zwierzętami ----
	"hutch": "Króliki rozmnażają się same, gdy samiec mieszka z samicami. Dawaj im jedzenie i wodę, a podrośnięte młode sprzedawaj, zanim zabraknie miejsca. Obornik z klatek to świetny nawóz do ogródka.",
	"cowshed": "Krowy doi się dwa razy dziennie: rano i po południu. Mleko zabiera wóz ze zlewni, a im lepsza pasza, tym jest go więcej. Krowa daje mleko po ocieleniu, więc co jakiś czas potrzebny jest byk albo inseminacja.",
	"pigsty": "Kup warchlaki, karm je zbożem, ziemniakami albo paszą i sprzedaj, gdy przybiorą na wadze. Maciora daje własne prosięta, więc nie trzeba ich kupować.",
	"pigPen": "Mała zagroda na początek. Świnka je resztki, które sąsiedzi wystawiają w wiadrach przed domami, więc pasza jest prawie za darmo. Gdy przybierze na wadze, sprzedaj ją w miasteczku.",
	"holding": "Trafiają tu zwierzęta, dla których zabrakło miejsca w budynkach. Nic cię to nie kosztuje. Zrób im miejsce i przenieś je do siebie albo sprzedaj do skupu.",
	"beast": "Karta jednego zwierzęcia: rasa, wiek, rodzice i młode. Rasowe zwierzęta są więcej warte i czasem rodzą jeszcze rzadsze młode.",
	# ---- ogród, pole, sad, pszczoły ----
	"garden": "Zaznacz grządkę, przekop ją i posiej. Potem podlewaj i piel, a po kilku dniach zbierz warzywa. Sprzedasz je na targu albo nakarmisz nimi króliki.",
	"field": "Zaznacz zagony, wybierz pracę i dodaj ją do kolejki: orka, siew, nawożenie, pielenie, żniwa. Pracujesz ręcznie albo ciągnikiem. Na łące rośnie siano dla krów.",
	"orchard": "Posadź drzewko wiosną albo jesienią i poczekaj, aż dorośnie. Przycinanie zimą i wiosną daje więcej owoców. Dojrzałe zbierz od razu, bo po kilku dniach spadają.",
	"apiary": "Pszczoły same zbierają nektar z tego, co kwitnie w okolicy. Gdy w ulu jest dość miodu, przygotuj puste słoiki i zrób miodobranie. Silna rodzina może odlecieć, więc zaglądaj do uli, a przed zimą dokarm słabe.",
	"hive": "W ulu mieszka jedna rodzina pszczół. Najpierw postaw ul, potem kup rodzinę w oknie pasieki. Do pracy przy pszczołach potrzebny jest kombinezon.",
	"beePavilion": "Kilka rodzin pszczół pod jednym dachem. Zimą jest im cieplej niż w zwykłych ulach. Rodziny kupisz w oknie pasieki.",
	"greenhouse": "Pod folią można siać o każdej porze roku i nie ma tam ślimaków. Ziemia szybciej wysycha, więc częściej podlewaj. Grządki ze szklarni znajdziesz w oknie ogródka.",
	"gardenBed": "Grządka to małe pole przy domu na szybkie warzywa: rzodkiewkę, sałatę, marchew. Przekop ją, posiej, podlewaj i zbierz.",
	"tree": "Drzewka owocowe rosną długo, ale potem dają owoce co roku. Lipy i akacje nie mają owoców, za to pszczoły zrobią z ich kwiatów droższy miód.",
	# ---- magazyny i warsztaty ----
	"barn": "Stodoła przechowuje siano i słomę. Bez niej szybko zabraknie miejsca na zapasy dla krów na zimę.",
	"granary": "Spichlerz przechowuje zboże. Dzięki niemu nie musisz sprzedawać od razu po żniwach, możesz poczekać na lepszą cenę.",
	"cellar": "Piwniczka przechowuje ziemniaki, kapustę i dynie. W chłodzie psują się dużo wolniej, więc sprzedasz je, gdy cena będzie dobra.",
	"workshop": "W warsztacie ze zwykłych plonów robisz własne wyroby, które są droższe i się nie psują. Wybierz przepis, poczekaj i odbierz gotowe. „Powtarzaj” robi kolejną porcję bez klikania.",
	"kitchen": "Z owoców, warzyw i jajek robi dżemy, soki, kiszonki i majonez. Wyroby są warte więcej niż składniki i się nie psują. Przygotuj puste słoiki.",
	"bakery": "Miele zboże na mąkę, a z mąki robi chleb, makaron i ciasta. Wyroby są warte więcej niż składniki. Potrzebne jest zboże z pola albo mąka z Młynar.",
	"dairyHouse": "Z mleka robi twaróg, masło i sery. Ser się nie psuje, a świeże mleko tak, dlatego opłaca się go robić. Potrzebne są własne krowy.",
	# ---- handel ----
	"market": "Targ działa w środę i sobotę rano. Wystaw towar na stragan, a kupujący zabiorą go sami. Cena zmienia się co dzień: gdy czegoś jest dużo, tanieje. Gdy się nie spieszysz, poczekaj na lepszą.",
	"shop": "Krysia kupuje jajka po stałej cenie, ale tylko kilka dziennie. Sprzedaje paszę, kury i narzędzia. Paszę da nawet na zeszyt, gdy zabraknie ci pieniędzy.",
	"town": "Skup w miasteczku kupuje każdy towar i każde zwierzę, bez limitu, ale taniej niż targ. Są tu też paliwo, nawóz, maszyny i mechanik. W niedzielę zamknięte.",
	"orders": "Mieszkańcy proszą o konkretny towar na termin i płacą więcej niż sklep. Przyjmij zamówienie, zbierz towar i oddaj go tutaj. Uważaj, sąsiedzi też je przyjmują.",
	"roadStand": "Połóż towar na ladzie, a przechodnie sami go kupią w ciągu dnia. Im lepsza opinia o tobie we wsi, tym częściej się zatrzymują.",
	"collector": "Kolekcjoner kupuje rasowe kury i jajka drożej niż wszyscy i ma własne okazy na sprzedaż. Zostaje tylko do wieczora, a o następnej wizycie powiedzą plotki.",
	"region": "Każda sąsiednia wieś lubi co innego i płaci inaczej. Wybierz wieś, zapakuj rower, wóz albo busik i wyślij. Gdy wozisz ciągle to samo, cena tam spada, więc zmieniaj wsie.",
	"agromax": "Wielki sklep podbiera klientów sąsiednim wsiom, a wtedy wsie płacą mniej za zwykły towar. Przyciągniesz ich z powrotem dostawami, degustacją, plakatami i festynem. Własnych wyrobów spadek cen nie dotyczy.",
	"bank": "Możesz pożyczyć pieniądze na budowę i oddawać je w ratach. Raty pobierają się same, a cały koszt widać przed podpisem. Za raty na czas bank ufa ci bardziej i pożycza więcej.",
	# ---- gospodarstwo i ludzie ----
	"build": "Tu stawiasz nowe rzeczy i rozbudowujesz stare. Kliknij „Postaw”, wybierz miejsce (zielony podgląd = można) i gotowe. Wyszarzony przycisk powie, czego brakuje. Zły wybór miejsca poprawisz w zakładce „Przestaw i usuń”.",
	"development": "Każdy nowy poziom daje punkt rozwoju. Wydaj go na gałąź, która ci się podoba: kury, ogród, króliki, pszczoły… Szczeble w gałęzi kupujesz od góry do dołu i każdy odblokowuje nowe budynki albo sprzęt.",
	"skills": "Za punkty umiejętności z nowych poziomów dostajesz stałe ulepszenia, na przykład lepsze ceny albo zdrowsze zwierzęta. Złota ramka oznacza, że możesz ją wziąć teraz.",
	"helper": "Pomocnik robi codzienne prace za ciebie. Wskaż mu miejsca (rewir) i zadania, najważniejsze na górze. Płacisz mu dniówkę, a wieczorem widać w raporcie, co zrobił i na co zabrakło czasu.",
	"manager": "Zarządca prowadzi gospodarstwo sam: sprzedaje, kupuje paszę, pilnuje prac. Włącz obowiązki i ustaw, ile może dziennie wydać. Nigdy nie zrobi długu.",
	"farm": "Przegląd całego gospodarstwa: zapasy, mleko, pogoda na najbliższe dni i lista budynków. Ubezpieczenie z zakładki Pogoda zwraca część strat po gradzie, suszy albo przymrozku.",
	"plot": "Na własnej działce postawisz więcej budynków, zrobisz pole albo łąkę. Zwykłą działkę kupujesz od razu. Gdy idzie na licytację, wygrywa najwyższa oferta.",
	"feature": "To naturalne miejsce na twojej działce. Kwiaty i las dają pszczołom nektar, stary sad owoce, a zrujnowaną stodołę wyremontujesz taniej, niż kosztuje nowa.",
	"device:section": "Sprzęt robi codzienne czynności za ciebie, dlatego zostaje więcej czasu na decyzje. Kupujesz go raz, niektóre urządzenia mają też małą opłatę dzienną.",
	# ---- postęp ----
	"league": "Pod koniec każdej pory roku komisja ocenia gospodarstwa w gminie w sześciu kategoriach. Najwięcej punktów w ciągu roku daje tytuł Gospodarza Roku. Druga zakładka pokazuje cztery drogi do zwycięstwa.",
	"board": "Ranking gospodarstw we wsi i najnowsze plotki. Plotki często zapowiadają, co się stanie za kilka dni, więc warto je czytać.",
	"book": "Zbierasz tu wszystkie rasy i miody, które pojawiły się w twoim gospodarstwie. Znak zapytania to coś jeszcze nieodkrytego.",
	"stats": "Liczby i wykresy twojego gospodarstwa. Nowe zakładki pojawiają się, gdy zaczynasz nową hodowlę albo uprawę.",
	"story": "Dziadek zostawił ci zeszyt z zadaniami. Jedno zadanie naraz, bez pośpiechu, a za każde jest nagroda. Fabułę możesz w każdej chwili wyłączyć.",
	"scenario": "Scenariusz ma cele i ograniczony czas. Im lepiej ci pójdzie, tym więcej kłosów dostaniesz na koniec.",
	"menu": "Tu zapiszesz i wczytasz grę, zmienisz grafikę, wielkość napisów i trudność. Gra zapisuje się też sama.",
	"newgame": "Wybierz tryb i to, od czego zaczynasz. Kod wsi tworzy zawsze tę samą okolicę, więc możesz się nim podzielić. Na pierwszy raz najlepsza jest swobodna gra z kurnikiem.",
}

## Okna bez „?”: krótkie ogłoszenia, pytania, rozmowy i narzędzia.
const WITHOUT := ["bankrupt", "confirm", "debug", "event", "glory_won", "league_review", "levelup", "message", "problems",
	"scenario_end", "scenario_intro", "story_talk"]

## Hasła o tej samej treści (okno → hasło, gałąź Rozwoju → hasło).
const SAME := {"rabbits": "hutch", "stand": "roadStand", "branch:poultry": "coop", "branch:garden": "garden", "branch:rabbits": "hutch",
	"branch:pigs": "pigsty", "branch:dairy": "cowshed", "branch:apiary": "apiary", "branch:orchard": "orchard"}


static func of(key: String) -> String:
	return TEXTS.get(SAME.get(key, key), "")
