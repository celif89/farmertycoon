# Kokoszkowo w Godocie 4 (etapy 6a i 6b)

Od etapu 6a główną wersją gry jest projekt **Godota 4** w folderze `godot/` (GDScript, bez C#).
Wersja przeglądarkowa (JavaScript, `src/`) zostaje jako **wzorzec** dla testu zgodności – nie dodajemy do niej
nowych funkcji. Błąd w logice naprawiamy w obu wersjach naraz (i test zgodności to sprawdza).

## Struktura

| Folder | Co tam jest | Odpowiednik w JS |
|---|---|---|
| `godot/sim/` | logika gry – klasy ze statycznymi funkcjami (`RefCounted`), **bez węzłów sceny, bez rysowania, bez UI** | `src/sim/` |
| `godot/sim/js.gd` (`J`) | odtworzenie zachowania JavaScriptu (zaokrąglenia, kolejność kluczy, sortowanie, liczby ↔ tekst) | – |
| `godot/data/` | dane gry (JSON) – **kopia** `src/data/` (`npm run sync-data`, test w CI) | `src/data/` |
| `godot/game/` | autoload `Game`: trzyma symulację, przyjmuje polecenia (`dispatch`), krok czasu, sygnały dla widoku, zapis | `src/main.js` |
| `godot/view/` | widok 3D (etap 6b): kamera, dzień/noc, warstwy świata, modele – przewodnik `docs/GODOT_WIDOK.md`; stary podgląd 2D w `view/debug/` | `src/view/` |
| `godot/ui/` | interfejs (etap 6b): HUD, menedżer okien, wszystkie okna gry, samouczek, F9 – przewodnik `docs/GODOT_UI.md` | `src/ui/`, `src/main.js` |
| `godot/main.tscn` | główna scena: świat 3D + interfejs | `index.html` |
| `godot/assets/` | modele z plików (krowa `.glb` – wczytywana w czasie gry, bez importu) | `public/models/` |
| `godot/tests/` | testy (własny mały framework), test zgodności, raport balansu | `tests/`, `scripts/` |

## Konwencje GDScript

- **Statyczne typowanie** wszędzie, gdzie wartość nie może być `null` (`state: Dictionary`, `data: Dictionary`, `-> float`, `-> bool`…).
  Gdzie w JS może przyjść `undefined`/`null` – `Variant` (bez typu).
- Nazwy funkcji i zmiennych `snake_case` (z JS: `dailyFeedNeed` → `daily_feed_need`), klasy `PascalCase`.
  **Klucze stanu i danych zostają w camelCase** (`farm.negativeDays`) – stan jest wspólny z wersją JS (zapis gry).
- Komentarze najważniejszych miejsc i teksty w grze **po polsku**; komentarze z JS przenosimy razem z kodem.
- Tabulatory (standard Godota), cudzysłowy podwójne.
- Stan gry to zwykłe `Dictionary`/`Array` z liczbami `float` (jak JSON) – bez klas, bez `Object`.
- `godot/sim` **nie** używa `Node`, `randf()`, `Time`, `OS`, plików – tylko `J`, `SimRng` i inne klasy z `godot/sim`.

### Klasy modułów

| JS (`src/sim/…`) | GDScript (`godot/sim/…`) | klasa |
|---|---|---|
| `rng.js` | `rng.gd` | `SimRng` |
| `data.js` | `data.gd` | `SimData` |
| `time.js` | `time.gd` | `GameTime` |
| `params.js` | `params.gd` | `Params` |
| `economy.js` | `economy.gd` | `Economy` |
| `state.js` | `state.gd` | `SimState` |
| `save.js` | `save.gd` | `SaveGame` |
| `simulation.js` | `simulation.gd` | `Simulation` (jedyna klasa z instancją) |
| `commands.js`, `rules.js`, `goals.js` | `commands.gd`, `rules.gd`, `goals.gd` | `Commands`, `Rules`, `Goals` |
| `animals.js`, `capacity.js`, `holding.js` | … | `Animals`, `Capacity`, `Holding` |
| `progression.js`, `land.js`, `market.js`, `goods.js`, `trade.js` | … | `Progression`, `Land`, `Market`, `Goods`, `Trade` |
| `orders.js`, `ranking.js`, `stats.js`, `gossip.js`, `breeds.js` | … | `Orders`, `Ranking`, `Stats`, `Gossip`, `Breeds` |
| `helpers.js`, `automation.js` | … | `Helpers`, `Automation` |
| `starts.js`, `worldgen.js`, `scenarios.js` | … | `Starts`, `Worldgen`, `Scenarios` |
| `events/index.js`, `events/branches.js` | `events/events.gd`, `events/branches.gd` | `Events`, `BranchEvents` |
| `farming/fields.js`, `work.js`, `weather.js`, `storage.js`, `machines.js`, `town.js` | `farming/…` | `Fields`, `Work`, `Weather`, `Storage`, `Machines`, `Town` |
| `farming/tick.js`, `herd.js`, `livestock.js`, `records.js`, `commands.js` | `farming/…` | `FarmTick`, `Herd`, `Livestock`, `Records`, `FarmCommands` |
| `nav/roads.js`, `yard.js`, `geom.js`, `routes.js`, `sites.js`, `animals.js` | `nav/…` | `NavRoads`, `NavYard`, `NavGeom`, `NavRoutes`, `NavSites`, `NavAnimals` |
| `branches/rabbits.js`, `apiary.js`, `orchard.js`, `village.js`, `commands.js` | `branches/…` | `Rabbits`, `Apiary`, `Orchard`, `Village`, `BranchCommands` |
| `ai/controller.js`, `farming.js`, `branches.js`, `automation.js` | `ai/…` | `AiController`, `AiFarming`, `AiBranches`, `AiAutomation` |

Spis wszystkich funkcji z sygnaturami: `godot/sim/API.md`.

## Tłumaczenie JS → GDScript (pułapki i jak je obchodzimy)

Wyniki muszą być **identyczne co do bitu** – inaczej test zgodności się rozjedzie. Dlatego:

1. **Liczby są zawsze `float`.** JSON w Godocie daje `float`, tak jak w JS jest jeden typ liczby.
   - Literały w obliczeniach pisz jako float: `x / 2.0`, `0.0`, `1.0`. Dzielenie dwóch `int` w GDScript to dzielenie całkowite!
   - `arr.size()` to `int` – w dzieleniu: `float(arr.size())`.
   - `%` na liczbach z gry → `fmod(a, b)` (ten sam znak co w JS). `Math.floor/ceil/abs/min/max` → `floorf/ceilf/absf/minf/maxf`.
   - **`Math.round` → `J.round`** (nie `roundf`: inaczej rozstrzyga połówki liczb ujemnych).
   - `Math.hypot` → `J.hypot` (algorytm V8, wynik co do bitu). `Math.max(...arr)` → `J.max_of(arr)`.
   - Indeks tablicy z liczby gry: `arr[int(i)]`. Liczby w tablicach-stałych w kodzie: `[1.0, 2.0]`.
   - W kodzie **nie wpisuj długich ułamków** (więcej niż ~15 cyfr) – Godot czyta je z błędem ostatniego bitu.
     Dane z JSON czyta `J.parse_json` (dokładnie).
2. **Liczba → tekst: `J.str(x)`** (5.0 → `"5"`, jak w JS; `str(5.0)` w Godocie daje `"5.0"`). Także w identyfikatorach:
   `"hen" + J.str(state.nextId)`. `x.toFixed(n)` → `J.to_fixed(x, n)`. `padStart` → `J.pad_start`.
   Szablony `{name}` w tekstach zdarzeń → `J.fill_text(text, vars)`. `s.replace('a', 'b')` (pierwsze wystąpienie) → `J.replace_first`.
3. **Porównania typów.** W GDScript `1.0 == "a"` i `true == 1.0` to **błąd**. Gdy typy mogą się różnić – `J.eq(a, b)` (= `===`).
   `null == cokolwiek` jest bezpieczne. Obiekty (słowniki/tablice) w JS porównuje się tożsamością: `a === b` → `is_same(a, b)` albo `J.eq`.
   **`==` na słownikach w Godocie porównuje zawartość** – nie używaj go do „to ten sam obiekt”.
4. **Prawdziwość.** W GDScript pusta tablica `[]`, pusty słownik `{}` i `0` są fałszem; w JS `[]` i `{}` to prawda.
   `if (x)` przy obiekcie → `if x != null`; przy liczbie → `if x != 0.0` (albo `J.truthy(x)`); `if (arr.length)` → `if arr.size() > 0`.
   Gdy nie wiesz – `J.truthy(x)`. `a || b` → `J.either(a, b)`, `a ?? b` → `J.nz(a, b)` (albo `a if a != null else b`).
5. **Brak klucza.** `obj.x` w JS daje `undefined`; `d.x` w GDScript przy braku klucza to błąd. Opcjonalne pola: `d.get("x")`,
   `d.get("x", domyślna)`. `obj?.a?.b` → sprawdź `null` po kolei. `'k' in obj` → `obj.has("k")`. `delete obj.k` → `obj.erase("k")`.
   `obj.x ??= v` → `if d.get("x") == null: d["x"] = v`.
   Nie wstawiaj do stanu kluczy z `null` tam, gdzie JS zostawia `undefined` (skrót stanu pomija `null`, ale `has()` nie).
6. **Kolejność kluczy.** `Object.keys/values/entries`, `for…in` → **`J.keys(d)`, `J.values(d)`, `J.entries(d)`**
   (w JS klucze-liczby `"1"`, `"12"` idą pierwsze, rosnąco; słownik Godota trzyma kolejność wstawiania).
   Klucze słowników są zawsze **tekstem**: `d[J.str(year)]`, nigdy `d[year]` z liczbą.
7. **Sortowanie: `J.sort(arr, func(a, b): return a.x - b.x)`** (stabilne jak w JS; `sort_custom` w Godocie nie jest stabilny
   i chce `bool`, a nie liczby). Kopia posortowana: `J.sorted(arr, cmp)`.
8. **Domknięcia (lambdy) kopiują zmienne lokalne.** `var n = 0; arr.map(func(x): n += 1)` NIE zmieni `n`.
   Gdy JS zmienia zmienną z zewnątrz w `forEach`/`reduce`/callbacku – użyj zwykłej pętli `for` albo słownika/tablicy jako „pudełka”.
   Callbacki, które JS przekazuje dalej (np. `exec`), to `Callable`: `exec.call(cmd)`.
9. **Tablice.** `includes` → `J.includes` (`Array.has(1)` nie znajdzie `1.0`!), `indexOf` → `J.index_of`,
   `find` → `J.find(arr, pred)` (zwraca `null`), `findIndex` → `J.find_index`, `arr[i]` poza zakresem → `J.at(arr, i)` (zwraca `null`, jak `undefined`),
   `arr.at(-1)` → `J.at(arr, -1)` / `arr.back()`, `splice` → `J.splice`, `filter/map/any/all/reduce` – wbudowane w `Array`
   (`reduce(func(acc, x): …, start)`), `[...a]` → `a.duplicate()`, `{...a, ...b}` → `J.merged(a, b)`, `Object.assign` → `J.assign`,
   `JSON.parse(JSON.stringify(x))` → `J.clone(x)`, `new Set/Map` → `Dictionary` (klucze tekst), `arr.length = 0` → `arr.clear()`.
10. **Losowość** tylko przez `SimRng.random(state)`, `SimRng.random_int`, `SimRng.pick` – **w tej samej kolejności co w JS**.
    Nie zamieniaj kolejności warunków z losowaniem (`a && roll()` musi losować tylko, gdy `a` jest prawdą – jak w JS).
11. **Parametry.** Obiekt rozkładany w JS (`{ sex = 'hen', ageDays = … } = {}`) → `opts: Dictionary = {}` i `opts.get("sex", "hen")`.
    Domyślna wartość wyliczana z danych → `null` w sygnaturze i `if x == null: x = …` w treści.
12. **Wyjątki.** `throw new Error(...)` (tylko błędy programisty) → `push_error(...)` i wyjście z funkcji.
13. **Polecenia.** Obiekty handlerów (`farmingHandlers = { sell(...) {…} }`) → funkcje `static func cmd_sell(state, data, farm, cmd) -> Dictionary`
    i `static func handlers() -> Dictionary` zwracające `{ "sell": cmd_sell, … }` (klucz = nazwa polecenia z JS, camelCase).
    Wynik polecenia: `{"ok": true, "events": [...]}` albo `{"ok": false, "error": "kod"}`.
14. **Stałe modułu** (`export const X = [...]`) → `const X := [...]` (tylko do odczytu!) albo `static var`, gdy kod je zmienia.
    Pamięć podręczna modułu (`const cache = new Map()`) → `static var _cache := {}`.
15. **Nowy klucz w słowniku: `d["klucz"] = v`**, nie `d.klucz = v` – zapis kropką brakującego klucza tworzy klucz typu `StringName`
    (`&"klucz"`), a nie `String`. `has`/`get` działają, ale to inny typ klucza niż ten z JSON-a.
16. **`Math.atan2` → `J.atan2`** (algorytm fdlibm, jak w V8). Wbudowany `atan2` Godota różni się na ostatnim bicie,
    a kąt wpływa na długość tras (minuty dojazdu w stanie gry).
17. **Wewnątrz klasy `J`** funkcje o nazwach jak wbudowane (`str`, `round`, `atan`) trzeba wołać z przedrostkiem `J.` –
    goła nazwa to funkcja Godota. (Tak powstał błąd „10.0 kg” zamiast „10 kg” w tekstach zdarzeń.)
18. **`undefined` a `null`.** Pole, którego JS nie ustawia, ma w GDScript **nie istnieć** (`has()` = fałsz); pole ustawione
    na `null` w JS – istnieje z `null`. Warunki typu `a.pregnantDays !== null` tłumaczymy wiernie
    (`a.has("pregnantDays") and a.pregnantDays != null` albo odwrotnie – zależnie od tego, co robi JS dla brakującego pola).

## Test zgodności (`npm run parity`)

Najważniejszy test etapu 6a: **Godot i JS grają te same gry i mają wyjść identyczne co do bitu.**

1. **Złote przebiegi (JS).** `scripts/parity/cases.js` – 35 przypadków po 80 dni (2 lata gry):
   4 starty × 3 trudności × 2 ziarna (konkurenci klasyczni/losowi, gracz-bot z różnymi profilami: careful, aggressive, breeder,
   orders, farmer, dairy, mixed, allround), 5 scenariuszy, piaskownica, własna trudność, „rozbudowane gospodarstwo”
   (duża farma z każdym budynkiem i urządzeniem), zapis JS → wczytanie → 30 dni, oraz dwa prawdziwe zapisy z przeglądarki
   (wersja 4 i 6 – przechodzą przez migracje). `scripts/parity/golden.js` gra je w JS i zapisuje dla każdego dnia:
   skrót całego stanu, skróty części stanu (każdy klucz, każde gospodarstwo osobno), kluczowe liczby gospodarstw, ceny,
   listę wszystkich poleceń (minuta, polecenie, wynik) i zdarzeń. Złote pliki trafiają do `godot/tests/parity/golden/`
   (nie są w repozytorium – generują się same, gdy zmieni się `src/sim`, `src/data` albo skrypty).
2. **Godot (headless).** `godot/tests/parity_runner.gd` gra te same przypadki i porównuje **dzień po dniu**.
   Gracza prowadzi ten sam autopilot (bot) co w JS – a więc porównujemy też jego decyzje (listę poleceń).
3. **Raport różnicy.** Przy pierwszej różnicy: numer dnia, pierwsze różne polecenie albo liczba, lista różnych części stanu,
   a skrypt dogrywa JS do tego dnia i wypisuje **„PIERWSZE RÓŻNE POLE”** – ścieżkę w stanie i obie wartości
   (zrzut stanu Godota: `godot/tests/parity/out/<przypadek>.day<N>.json`).
4. **Skrót stanu** (`J.canon` = `scripts/parity/canon.js`): klucze posortowane, pola `null` pominięte,
   liczby jako `Math.round(x × 10⁶)`, SHA-1. Ten sam algorytm po obu stronach.

Opcje: `npm run parity -- --case kurnik` (filtr), `--jobs 4` (procesy Godota naraz), `--fresh` (nowe złote przebiegi),
`--golden-only`, `--no-diff`. Wynik: `godot/tests/parity/out/summary.json`. **Złotych przebiegów nigdy nie zmieniamy pod Godota** –
różnica to błąd tłumaczenia (albo błąd w JS – wtedy poprawka w obu wersjach).

Stan na koniec etapu 6a: **35/35 przypadków, 2650 dni gry zgodnych co do bitu.**

## Pozostałe testy i narzędzia

- **Framework testów: własny, mały** (`godot/tests/test_case.gd` + `run_tests.gd`, ~100 linii). Dlaczego nie GUT/gdUnit4:
  testujemy czystą logikę (bez scen), potrzebne są tylko asercje i uruchamianie w trybie headless z kodem wyjścia dla CI;
  zero zależności = nic do instalowania, nic się nie rozjedzie przy aktualizacji Godota. Testy: `godot/tests/test_*.gd`,
  metody `test_*`. Uruchomienie: `npm run godot:test` (albo `npm run godot:test -- test_capacity`).
- `godot/tests/compile_all.gd` – sprawdza, że każdy skrypt się kompiluje (pierwszy krok CI).
- **Raport balansu**: `npm run godot:sim` – odpowiednik `npm run sim -- --start all --scenario all`, liczony w Godocie
  (`godot/tests/balance_report.gd`) i porównany z JS przebieg po przebiegu.
- **Dane**: `npm run sync-data` kopiuje `src/data` → `godot/data`; `npm test` (`tests/godotData.test.js`) i CI sprawdzają, że kopie są identyczne.
- **CI**: `.github/workflows/godot.yml` – pobiera Godota, sprawdza dane, kompiluje, testy, test zgodności, raport balansu.

## Renderer

- **Komputer: Forward+** (Vulkan / Metal / D3D12) – miękkie cienie (PSSM), cieniowanie otoczenia (SSAO) i odbite światło (SSIL),
  poświata (glow), mgła oddalenia, rozmycie brzegów kadru („makieta”, tilt-shift), MSAA 4×.
- **Telefon i tablet: Mobile** (`rendering_method.mobile`) – te same cienie i światło bez SSAO/SSIL; drobne rośliny bez cieni,
  trawa w kawałkach z zasięgiem widoczności (`visibility_range_end`).
- **Przeglądarka: Compatibility** (WebGL 2, `rendering_method.web`) – bez SSAO i części poświaty; ten sam tryb jest zapasem na stary sprzęt
  bez Vulkana (`rendering_device/fallback_to_opengl3`). Podgląd bez eksportu: `--rendering-method gl_compatibility --rendering-driver opengl3`.
  Pułapki: `OUTPUT_IS_SRGB` jest tam `true` i kolor wierzchołków jest już przeliczony (używaj `vertex_color()` z `common.gdshaderinc`,
  inaczej wychodzą ciemne neony); światła dodają się jaśniej – osobne mnożniki `_sun_k`, `_ambient_k`, `_night_k`, `_lamp_k` w `day_night.gd`.
- Jakość (Menu → Jakość grafiki) przełącza `DayNight.apply_quality` (cienie, SSAO, DOF, poświata).
- Kolory i śnieg/wiatr/pory roku: jeden shader `godot/view/kit/toy.gdshader` + globalne parametry (`[shader_globals]` w `project.godot`).
- Pomiar: `godot/tests/tools/shot.gd` wypisuje wywołania rysowania, trójkąty i pamięć grafiki; `tests/tools/tri_report.gd` – trójkąty
  w podziale na części świata (szukanie „ciężkich” miejsc).

## Zapis gry i import z przeglądarki

- Zapis: `user://zapis.json` (na Macu: `~/Library/Application Support/Godot/app_userdata/Kokoszkowo/`), format **identyczny jak w przeglądarce**:
  `{ version, savedAt, state, ui }`, te same migracje (`godot/sim/save.gd`). Zapis automatyczny co 60 s i przy zamknięciu.
- Zapisy jak w przeglądarce: zwykła gra / scenariusz i osobno piaskownica (sloty), zapis co minutę, przy zamknięciu i zejściu aplikacji w tło.
- **Import**: Menu → „Importuj zapis z przeglądarki” – plik z gry w przeglądarce (Menu → „⬇️ Eksportuj zapis do pliku”, `kokoszkowo-zapis-dzien-N.json`).
  Test zgodności sprawdza: zapis JS → wczytanie w Godocie → 30 dni = 30 dni w JS (przypadki `zapis-js`, `zapis-v4`, `zapis-v6`).

## Eksport

`godot/export_presets.cfg`: Windows, macOS, Android, iOS. Każdy preset dołącza `data/*.json` i `assets/*` (to nie są „zasoby” Godota)
i pomija `tests/`. Do eksportu trzeba pobrać w Godocie szablony eksportu (Editor → Manage Export Templates);
Android wymaga Android SDK i klucza, iOS – Xcode i konta Apple (`app_store_team_id`).

## Gra w przeglądarce

- Adres: `https://celif89.github.io/farmertycoon/godot/`. Każdy push na `main` buduje i publikuje ją sam (`.github/workflows/deploy.yml`);
  stara gra (Three.js) zostaje pod `…/farmertycoon/`, zapisy obu są osobne.
- Lokalnie: `npm run godot:web [-- --out folder] [--debug]` → `dist/godot/` (po `npm run build`, bo Vite czyści `dist/`). Potrzebne szablony „Web”.
  Preset „Web”: bez wątków (GitHub Pages nie wysyła nagłówków COOP/COEP), strona wczytywania `godot/web/shell.html`.
- **Czcionki**: przeglądarka nie daje grze czcionek systemu. Emoji i symbole są w `ui/fonts/EmojiWeb.ttf` i `SymbolsWeb.ttf` – tylko znaki użyte
  w grze. Po dodaniu nowego emoji: `python3 scripts/web-fonts.py` (pilnuje tego `tests/ui/test_web_fonts.gd`). `Label3D` zawsze z `UITheme.font(...)`, nie `SystemFont`.
- **Zapis**: `user://` to IndexedDB, ale Godot przepisuje tam pliki dopiero po kilku klatkach – zamykana karta by nie zdążyła. Dlatego przy chowaniu karty
  `WebBridge.stash_save` odkłada kopię w `localStorage`, a `Game._restore_stash` oddaje ją przy starcie (jeśli nie jest starsza od pliku).
- `game/web_bridge.gd` (`WebBridge`): zamknięcie karty, pobranie i wybór pliku zapisu, schowek.
- Ekrany Retina: świat 3D liczony w mniejszej rozdzielczości (`DayNight._web_resolution`, zależnie od jakości), interfejs ostry; na dotyku domyślnie „zrównoważona”.
- Surowe pliki wczytywane w czasie gry (`assets/`: `.glb`, `noise.png`) muszą mieć obok `.import` z `importer="keep"` – inaczej eksport ich nie dołączy.
- Test w prawdziwej przeglądarce: `node scripts/godot-web-e2e.cjs [folder] [--shots folder] [--save zapis.json]`.

## Jak dodawać nowe rzeczy

1. Najpierw logika w `godot/sim` + test w `godot/tests/test_*.gd`.
2. Potem widok (`godot/view`) i interfejs (`godot/ui`) – tylko czytają stan i wysyłają polecenia przez `Game.dispatch`.
3. Liczby balansu – w `src/data/*.json` (jedno źródło), potem `npm run sync-data` (CI pilnuje zgodności kopii).
   Tylko w Godocie: `sim/relocate.gd` (`moveObject`, `removeObject`) – boty tego nie używają, więc zgodność zostaje.
4. Wersja JS nie dostaje nowych funkcji. Błąd logiki naprawiamy w obu wersjach i sprawdzamy `npm run parity`.
   Nowa mechanika tylko w Godocie, która zmienia przebieg gry, musi być wyłączona w przypadkach zgodności
   (opcja gry / dane) – wtedy test dalej pilnuje całej przeniesionej części.

## Etap 6.1 – okolica i fabuła (tylko Godot)
- Włącza je `Simulation.enable_region(fabuła)` – woła je `Game` przy nowej grze i po wczytaniu. Test zgodności, raport balansu i scenariusze
  tego nie robią, więc stan i losowość są wtedy co do bitu jak w JS. Wersja zapisu bez zmian (dodatkowe klucze `state.region`, `farm.region`, `farm.story`).
- `sim/region.gd` + `data/region.json`: cztery wsie z własnymi cenami (`likes`), nasyceniem kategorii (`purse`, odnawia się co dzień), „brakuje towaru”
  (`need`), pojazdami i wagami. Cena wsi = cena odniesienia u nas (`Trade.reference_price`) × gust × nasycenie × umowy z fabuły.
  Polecenia `sendTrip`, `buyVehicle`, `setRoute`; zdarzenia `tripStarted/Arrived/Returned`, `regionNeed`, `routeSkipped`. Pieniądze przychodzą po powrocie.
- Nowa wieś = wpis w `region.json` (+ `order`) i osoba w `story.json → people`. Nowy pojazd = wpis + model w `view/models/transport.gd` + `trips_layer.gd`.
- `sim/story.gd` + `data/story.json`: rozdział = `when` (kiedy), `intro` (kwestie), opcjonalny `choice` (koszt, reputacja, `flag`, `mods`), `goal` (`trip`/`sell`/`contract`/`trust`/`trustAll`),
  `outro` (`if`/`ifNot` = flaga z wyboru), `page` (kartka), `reward`. **Nowe rozdziały dopisuj na końcu listy** – kto skończył fabułę, dostanie je sam.
  Stałe nagrody i skutki wyborów to `farm.mods` (`regionPrice:<wieś>`, `regionBuy:<wieś>`, `vehiclePrice:<pojazd>`, zwykłe parametry), nie `if`-y.
- Testy: `tests/test_region.gd`, `tests/ui/test_region_panels.gd` (cała fabuła klikana przyciskami). F9 → „Okolica i fabuła”.

## Etap 6.2 – zaufanie wsi i umowy na dostawy (tylko Godot)
- `sim/deals.gd` – zaufanie `farm.region.trust[wieś]` (0–100, progi i premie w `region.json → trust.tiers`: cena sprzedaży, cena zakupów, wielkość umów)
  i rozliczanie dostaw. Rośnie po dojechaniu do wsi w `Region._arrive` (kurs, wartość, trafiony brak), od dostaw i od końca umowy; spada tylko po spóźnieniu i zerwaniu.
  Parametr `trustGain` (fabuła) mnoży przyrost. Ten plik nie importuje `region.gd` (to `region.gd` korzysta z niego).
- `sim/contracts.gd` – propozycje `farm.region.offers[wieś]`, umowy `farm.region.contracts[wieś]` (jedna na wieś), polecenia `signContract {village, size}`,
  `declineOffer`, `cancelContract`. Ilość w propozycji wynika z tego, co gospodarstwo realnie ma (kury, udój, magazyn), warianty `contract.sizes`.
  Cena stała (parametr `contractPrice`), towar z umowy nie zbija cen we wsi, nadwyżka sprzedaje się zwyczajnie. Wolno dowieźć na zapas.
  Pierwsze spóźnienie: −3 zaufania i `graceDays` dni więcej, drugie: umowa przepada (−10). Pieniędzy nikt nie zabiera.
- Automatyzacja: stały kurs (`Region.route_cargo`) najpierw pakuje najbliższą dostawę z umowy, także z zapasu „w domu”.
- Zdarzenia: `trustTier`, `contractOffer/Signed/Part/Done/Remind/Late/Broken`. Losowość z `state.region.rng`.
- Fabuła: cel `contract` sam pilnuje propozycji (`Contracts.ensure_offer`, `story: true` – krótsza, bez progu zaufania, po terminie przychodzi nowa).
- Zapisy z 6.1: `Deals.ensure` przelicza dotychczasowe kursy na zaufanie. Testy: `tests/test_contracts.gd`. F9 → „Umowy i zaufanie +20”.

## Etap 6.3 – bank, kredyt i koniec „Spadku po dziadku” (tylko Godot)
- `sim/bank.gd` + `bank.json` – `farm.bank` (konto, zaufanie banku `score` 0–100, `loan`, `bill`), tylko dla gracza i tylko po `enable_region`
  (w scenariuszach brak – tam zostaje stary dług `debt`). Polecenia `openAccount`, `takeLoan {amount, plan}`, `repayLoan {amount}`, `payBill {amount}`.
- **Kredyt**: limit = `amount.base` + część majątku (`tiers[].share`), jeden naraz, `plans` = liczba rat, rata = równa część + odsetki od reszty
  (parametr `loanRate`). `Bank.terms` liczy dokładnie to, co zostanie pobrane (test). Rata pobiera się sama o `dueHour`.
- **Kredyt nie może zaszkodzić**: nigdy nie robi debetu (więc nie prowadzi do bankructwa). Brak pieniędzy → `graceDays` dni czekania, potem
  rata przesuwa się o okres z małą opłatą `lateFee` i spada zaufanie banku. Nie osłabiaj tej zasady.
- Statystyki: pożyczka i spłata kapitału idą przez `Economy.add_cash` (to nie przychód ani wydatek), odsetki = kategoria `bank`. Dług odejmuje się od majątku.
- `bill` – wpłaty na wspólny cel z fabuły: bez odsetek i terminu, po trochu.
- Nowe cele fabuły: `account`, `bill` (kwota z `bill` wybranej opcji), `contractAny`, `tour`; opcja wyboru może mieć też `score`, `trust` i `later`
  (premia dopiero po ukończeniu rozdziału). Dokąd prowadzi cel (mapa czy bank): `ui/goal_link.gd`.
- Zdarzenia: `bankOpen`, `accountOpened`, `bankTier`, `loanTaken/Remind/Paid/Repaid/Late/Extended/Done`, `billPaid/Done`. Testy: `tests/test_bank.gd`.
  F9 → „Bank: konto, zaufanie, rata dziś”.

## Etap 7.1 – warsztaty i własne wyroby, AGROMAX wchodzi do gry (tylko Godot)
- **Dane** `processing.json` (towary, budynki `kitchen/bakery/dairyHouse`, przepisy, urządzenie, odblokowania). To dodatek do danych wspólnych:
  `SimData.full_data()` = `game_data()` + `SimData.extend`. `enable_region` podmienia `sim.data` na pełne dane (scenariusze, parity i raport balansu
  dalej widzą same dane wspólne – dlatego zgodność z JS zostaje 1:1). `Game.data` = `sim.data`; widok i modele biorą `full_data()`.
- **Logika** `sim/processing.gd`: warsztat to zwykły budynek ze stanowiskami `b.slots = [{job, plan}]`. `startBatch {buildingId, recipe, n, slot?, repeat?}`,
  `collectBatch {buildingId}`, `cancelBatch {buildingId, slot}` (składniki wracają), `setBatchPlan {buildingId, slot, repeat}` albo `{buildingId, keep}`.
  Czas nie zależy od liczby porcji. Poziom warsztatu = więcej stanowisk, większe porcje, szybsza robota i nowe przepisy.
- **Automatyzacja**: „Powtarzaj” (plan), obchód gospodarza odbiera sam, a „Budzik i wózek” (`workshopTimer`) prowadzi warsztat bez gracza. `keep` = zapas składników,
  którego warsztat nie ruszy; mleko dla serowarni = `setDairyReserve`.
- **Zbyt**: kategoria `homemade` („Wyroby”) – skup, targ, wsie, umowy jak każdy towar. Premia za wyroby: parametr `homemadePrice` (`Region._bonus`).
  Losowość cen wyrobów idzie z `state.region.rng`, żeby reszta wsi grała tak samo jak bez nich (test `test_off_by_default_and_without_side_effects`).
- **Fabuła**: 6 rozdziałów po „Kartce” (tablica, sloik, otwarcie, etykieta, polka, oferta), nowa postać – pani Sylwia, kierowniczka AGROMAX-u. Cele: `workshop`,
  `make` (sztuki od początku rozdziału), `makeKinds` (różne wyroby od początku gry), `sellMade` (zł za wyroby w dowolnych wsiach); nagroda może mieć `items`.
  Zapisy ze skończonym „Spadkiem” same dostają nowe rozdziały.
- **Widok**: `view/models/workshops.gd` (meta `chimney` → dym, gdy trwa robota), tablica AGROMAX-u przy skrzyżowaniu (`farm_layer._sync_billboard`).
- Nowy wyrób = wpis w `items` (z `trade`) i `recipes` w `processing.json`; test pilnuje, że wyrób jest wart więcej niż składniki (1,15–2,9×).
- Zdarzenia: `batchStarted/Ready/Collected/Cancelled`, `batchPlanSet`. Testy: `tests/test_processing.gd`. F9 → „Warsztaty i składniki”.

## Etap 7.2 – AGROMAX jako konkurent (tylko Godot)
- **Dane** `agromax.json`, **logika** `sim/agromax.gd`, stan `farm.region.agro` (`open, share, promo, bus, posters, tasted, watch…`; brak = AGROMAX jeszcze nie działa).
- **`share`** – ilu klientów wsi (0–100) jeździ do AGROMAX-u. Progi `tiers` dają mnożnik ceny (`price_factor` w `Region.price` i `Region.quote`).
  Nie dotyczy wyrobów (`immune`), cen z umów, targu ani skupu – każdy towar dalej ma pewny zbyt. Co północ rośnie (`growth`; zaufanie i plakaty spowalniają),
  spada po kursie z towarem (`visited`), dostawie z umowy, degustacji i festynie.
- **Gazetka**: promocja na jedną kategorię, zapowiedź dzień wcześniej, niższa cena we wsiach poza „Kupuje u swoich”. **Autobus**: zapowiedź 4 dni wcześniej;
  kurs z towarem za co najmniej `minValue` zł do tej wsi = odjeżdża pusty.
- **Polecenia**: `agroTasting {village}`, `agroPosters {village}`, `agroFest`, `setAgroWatch {on, keep}`. **Automatyzacja**: „Krysia pilnuje” (`watch_commands`,
  raz dziennie o 9:00, `byMachine`), stały kurs z woźnicą i powtarzające się warsztaty – razem trzymają wsie bez gracza.
- **Otwarcie**: rozdział z `"opens": "agromax"` (`grosze`), a bez fabuły – poziom `openLevel`. Losowość z `state.region.rng`.
- **Fabuła**: 6 rozdziałów (grosze, autobus, stol, dyrektor, festyn, identyfikator), dyrektor Norbert. Cele `agroOwn`, `agroStop`, `agroTasting`, `agroFest`;
  wybory przez parametry `agroCut`, `agroGrowth`, `homemadePrice`, `contractPrice`.
- **Widok**: sklep `view/models/agromax.gd` (`farm_layer._sync_store`): stoi od „Wielkiego otwarcia” albo od chwili, gdy AGROMAX działa; baner = promocja z gazetki,
  autobus znika z parkingu w dniu kursu. Miejsce na łące trzyma `world_layer._spots`.
- **Okna**: `agromax` (HUD 🏬), wiersze w oknie okolicy i znaczki na mapie, „Na dziś” pokazuje autobus i promocję.
- Zdarzenia: `agroOpen, agroTier, agroPromo, agroPromoEnd, agroBus, agroBusGone, agroBusEmpty, agroTasted, agroPosted, agroFest`. Testy: `tests/test_agromax.gd`,
  `tests/ui/test_region_panels.gd`. F9 → „AGROMAX: promocja i autobus”, „Klienci ±20”.
- Tempo (40 dni, zaufanie 35): bez działania wsie dochodzą do 85; kurs za ok. 150 zł dziennie daje 3 wsie w ok. 17 dni, sama Krysia w ok. 13, Krysia z kursami w ok. 9.

## Etap 7.3 – potęga: Gospodarz Roku, zarządca, drogi (tylko Godot)

Liczby i teksty: `src/data/potega.json` (trzy części: `league`, `manager`, `glory`). Z fabułą otwierają to rozdziały (`opens: league | manager | smile`),
bez fabuły otwiera się samo na poziomie `openLevel` o 8:00. W piaskownicy działa tylko zarządca, w scenariuszach nic.

**Plebiscyt** – `sim/league.gd`, stan `farm.league`, polecenie `joinLeague`.
- Sześć kategorii, razem 100 punktów. Gracz, Heniek i Grażyna dostają punkty z prawdziwego stanu gospodarstwa (`values`), gospodarze z innych wsi z danych
  (`champions`, z każdym przeglądem lepsi o `grow`, najwyżej `growMax`, w każdej porze roku wahanie `swing`).
- Przegląd w ostatni dzień pory roku o 17:00 (`leagueReview`), po zimie tytuł roku (`leagueYear`, potrzeba `year.minReviews` przeglądów). Nie ma żadnych kar.
- `league.points/place` liczą się co godzinę (fabuła i pasek czytają je bez dostępu do `state`).

**Zarządca** – `sim/manager.gd`, stan `farm.manager`, polecenia `hireManager {person}`, `fireManager`, `setManager {duties, limit, reserve, keep}`.
- Nie ma skrótów: `Simulation.run_manager()` wysyła zwykłe polecenia z `byMachine` i `byManager` (najwyżej jeden obowiązek na minutę), więc obowiązują go ceny,
  pojemność i godziny otwarcia. Zdarzenia dostają `byManager: true`, a interfejs nie robi z nich dymków (`_mute` w `game_events.gd`).
- Obowiązki: obchód, zakupy, pole (sieje to samo co ostatnio; pusty zagon zostawia graczowi), warsztaty (szanuje „Powtarzaj”), kursy, skup, degustacje.
- Dniówka o północy; bez pieniędzy nie pracuje (`idle`) i nigdy nie robi długu. Zaleta osoby to wpis w `farm.mods` z `src: "manager"`, znika po zwolnieniu.
- Raport o 20:00 (`managerReport`), a `Manager.advice` to lista spraw, które zostają graczowi.

**Drogi do potęgi** – `sim/glory.gd`, stan `farm.glory`. Cztery drogi po cztery kroki, czyli warunki zwycięstwa. Kroki zaliczają się same co godzinę i zostają na zawsze,
a po zwycięstwie gra toczy się dalej. Zdarzenia `gloryStep`, `gloryWon {road, count, all}`. Nowa miara kroku = gałąź w `Glory.metric`.

**Fabuła**: 6 rozdziałów (`zgloszenie` … `gospodarz`), cele `leagueJoin`, `leaguePoints`, `leagueWin`, `managerDays`, `glorySteps`.
**Widok**: pomnik `view/models/monument.gd` na placu (`ViewLayout.MONUMENT`), rośnie z każdą wygraną drogą. **F9**: „Plebiscyt i zarządca”, „Przewiń do komisji”,
„Wygraj drogę do potęgi”. Zrzuty: `potega=1` w `shot.gd` (liczba = wygrane drogi) i `ui_shot.gd`. Test: `tests/test_potega.gd`.

## Płynność w przeglądarce (co ją psuło i czego pilnować)
- **Pytania do karty graficznej**: Godot co klatkę woła `getParameter(SCISSOR_TEST)`, co zatrzymuje grę do końca pracy karty (ok. 5 ms).
  `web/shell.html` odpowiada z pamięci (nakładka na `enable/disable/getParameter`).
- **`Params.param`** ma indeks efektów – przeszukiwanie drzewka przy każdym parametrze zabierało większość czasu symulacji.
- **Autozapis po kawałku** (`game/save_job.gd`, 1,5 ms na klatkę); zapis ręczny i przy zamykaniu karty – od razu.
- **Strażnik płynności** (`DayNight.watch_fps`): < 50 kl./s przez 3 s → mniejsza rozdzielczość świata i cieni; gdy to nic nie daje – powrót.
- **Okna**: `ScrollContainer` w oknie zawsze `SCROLL_MODE_RESERVE`, nigdy AUTO – znikający pasek + zawijane napisy = nieskończony układ i zawieszona gra.
- **Okna budują się po kawałku**: najwyżej ok. 7 ms na klatkę (`UIKit.may_work/work`), tylko to, co się zmieniło i co widać –
  `UIPanel.part(klucz, box, podpis, render)`, `row_list(klucz, box, [[id, podpis, fabryka]…])`, tabela `set_rows(rows, cell, sig)`.
  Opis w `docs/GODOT_UI.md`. Testy bez klatek ustawiają `UIKit.instant = true` (robi to `run_tests.gd`).
- **Kod okien** wczytuje się raz, przy starcie (`UIRoot.preload_panels`, ok. 2 s pod ekranem „Wczytuję wieś…”); wcześniej pierwsze otwarcie
  każdego okna zacinało grę na 0,1–0,3 s.
- **Emoji i pogrubienia**: czcionka domyślna silnika też jest nasza (`UITheme.build` → `ThemeDB`). Bez tego każdy napis z emoji
  szukał znaku w systemie (0,5–1,5 ms), a pierwsze `[b]` w oknie kosztowało w przeglądarce prawie sekundę.
- Rzeczy zmienne rzadko licz w warstwach widoku co pół sekundy (`traffic_layer._slowly`), nie co klatkę. Przezroczystość sztuk: `instance uniform`,
  bo `GeometryInstance3D.transparency` nie działa w przeglądarce.
- Pomiary: `tests/tools/perf.gd` (czas skryptów na klatkę, `big=1`), `draw_report.gd` (wywołania rysowania), `ui_fuzz.gd` (rozciąga i zwęża każde okno; też w CI;
  z `perf=1` mierzy otwarcie i odświeżenie każdego okna).

## Na Macu – instrukcja dla autora

1. **Godot**: pobierz Godot 4.7 (Standard, nie .NET) z godotengine.org i przeciągnij do Programów
   (masz już: `/Applications/Godot.app`).
2. **Otwórz projekt**: uruchom Godota → „Import” → wskaż plik `godot/project.godot` w folderze repozytorium → „Import & Edit”.
   Pierwsze otwarcie chwilę trwa (Godot importuje pliki).
3. **Uruchom grę: F5** (albo ▶ w prawym górnym rogu). Otworzy się gra: wieś w 3D, pasek u góry, okna – jak w przeglądarce.
   Grę najlepiej uruchamiać w osobnym oknie: Editor → Editor Settings → Run → „Embed Game on Next Play” wyłączone
   (wbudowany podgląd w zakładce „Game” jest mniejszy i ma czarne pasy).
4. **Testy** (w Terminalu, w folderze repozytorium; potrzebny Node.js jak dla wersji przeglądarkowej):
   - `export GODOT=/Applications/Godot.app/Contents/MacOS/Godot` (skrypty same też szukają Godota w tym miejscu),
   - `npm run godot:test` – testy jednostkowe Godota,
   - `npm run parity` – test zgodności (pierwszy raz kilka–kilkanaście minut; na końcu „Zgodność: 35/35”),
   - `npm run godot:sim` – raport balansu z Godota porównany z JS.
5. **Sterowanie**: lewy przycisk (trzymaj i ciągnij) – przesuwanie mapy, kółko – przybliżenie, wciśnięte kółko albo prawy przycisk
   i ruch – obrót oraz pochylenie, Q/E – obrót o 90°, WASD – przesuwanie;
   na gładziku Maca: dwa palce – przesuwanie, szczypanie – przybliżenie. Klawisze jak w przeglądarce (I, K, B, P, G, M, O),
   F9 – panel testowy (tylko z edytora). Stary podgląd 2D: `godot/view/debug/preview2d.tscn` (prawy przycisk → Run This Scene).
6. **Test dotyku** (Linux / CI z xvfb): `xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 800x1280 --script res://tests/tools/touch_e2e.gd`
   – stuknięcie w kurnik, zamykanie okna, przesuwanie, szczypanie, „urwany” gest; na Macu to samo bez `xvfb-run`.
