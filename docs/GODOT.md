# Kokoszkowo w Godocie 4 (etap 6a)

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
| `godot/view/`, `godot/ui/` | na razie podgląd symulacji (pełny widok i interfejs – etap 6b) | `src/view/`, `src/ui/` |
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

## Test zgodności

`npm run parity` (szczegóły w sekcji poniżej, po etapie 6a-3).

## Jak dodawać nowe rzeczy

1. Najpierw logika w `godot/sim` + test w `godot/tests/test_*.gd`.
2. Potem widok (`godot/view`) i interfejs (`godot/ui`) – tylko czytają stan i wysyłają polecenia przez `Game.dispatch`.
3. Nowe liczby balansu – do `src/data/*.json`, potem `npm run sync-data` (CI pilnuje zgodności kopii).
