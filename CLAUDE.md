# CLAUDE.md – zasady projektu „Kokoszkowo” (farmertycoon)

Gra przeglądarkowa: lekki tycoon o polskiej wsi. Three.js + Vite, JavaScript (moduły ES), UI w HTML/CSS.
Autor nie jest programistą: kod pisze Claude. Komentarze najważniejszych miejsc **po polsku**, teksty w grze po polsku.
Na końcu każdego etapu: podsumowanie po polsku + instrukcja „dla nie-programisty”.

## Architektura (obowiązkowa)

- `src/sim/` – czysta logika gry (stan, czas/kalendarz, zwierzęta, rynek, zdarzenia, poziomy, boty, cele, zapis).
  - **Nie importuj Three.js ani niczego z DOM** (`document`, `window`, `localStorage`). Musi działać w Node.
  - **Żadnego `Math.random()`** – tylko generator z ziarnem `src/sim/rng.js` (stan w `state.rng`).
  - Stan gry to zwykły obiekt JSON (bez klas/funkcji) → zapis = `JSON.stringify`.
  - Publiczne API: `src/sim/index.js`.
- `src/view/` – Three.js. Tylko **czyta** stan symulacji i reaguje na jej zdarzenia. Ma własną losowość (`view/rand.js`), która nie wpływa na wynik gry.
- `src/ui/` – HUD i okna (HTML/CSS). Akcje gracza wysyła wyłącznie przez `game.dispatch(command)`.
- `src/main.js` – pętla gry, prędkości czasu, zapis w localStorage, spina sim/view/ui.

### Stan: lista gospodarstw
`state.farms` – gracz (`ownerType: 'player'`) i boty (`'ai'`, później `'remote'`) mają **identyczną strukturę**:
gotówka, magazyn, kurniki (`coops`), zwierzęta (`animals`: kury, koguty, pisklęta), stragan, reputacja, PD/poziom/umiejętności, statystyki.
Działki: `src/data/map.json` + `state.land` (właściciele, licytacja; logika `src/sim/land.js`, kurniki stawiane na siatce z obrotem i kolizjami – `canPlace`).
Rynek: `state.market`, zdarzenia: `state.events`, plotki: `state.gossip`, zamówienia: `state.orders` (`src/sim/orders.js`),
rasy i Księga kur: `src/sim/breeds.js` + `breeds.json`, pomocnik: `farm.helper`, statystyki i wykresy: `src/sim/stats.js`.

### Polecenia (commands)
Każda akcja to obiekt **z `farmId`**, np. `{ type: 'collectEggs', farmId, coopId }`, `{ type: 'sell', farmId, place: 'shop', item: 'egg', qty }`,
`{ type: 'marketList', farmId, qty, price? }`, `{ type: 'buyHen', farmId }`, `{ type: 'learnSkill', farmId, skillId }`,
`refillWater`, `cleanCoop`, `acceptOrder`/`fulfillOrder`, `hireHelper`, `buildCoop` (`plotId, pos, rot`), `buyPlot`/`bidPlot`, `collectorBuy`/`collectorSell`, `moveAnimal`.
Pomocnik też wykonuje pracę przez `dispatch`.
Jedyne wejście: `Simulation.dispatch(command)` → `{ ok, events }` albo `{ ok: false, error: 'kod' }`.
Gracz i boty (`src/sim/ai/controller.js`) używają tego samego dispatch i tych samych reguł – boty nie mają skrótów do stanu.
Kody błędów tłumaczy `src/ui/texts.js`. Nowe polecenie = nowy handler w `src/sim/commands.js` + test.

### Modyfikatory zamiast if-ów
- Umiejętności (`skills.json`) działają przez `param(data, farm, 'nazwaParametru', bazowa)` w `src/sim/params.js`.
  Nowa gałąź drzewka = same dane (efekt `{ param, op: 'mul'|'add', value }`), bez `if (hasSkill(...))` w kodzie.
- Poziom trudności (`difficulty.json`) – tylko przez `difficultyParam(state, 'nazwa')`. Żadnych `if (level === 'hard')`.
- Odblokowania poziomów (`progression.json → unlocks`) – przez `isUnlocked(data, farm, 'funkcja')`.

### Zdarzenia
Symulacja emituje zdarzenia (m.in. `eggLaid`, `henToNest`, `henNesting`, `henLeftNest`, `henAte`, `eggsCollected`, `sold`,
`henBought`, `levelUp`, `eventHappened`, `eventForewarned`, `marketOpened`, `gossip`, `dayStarted`, `goalCompleted`,
`rareHatched`, `orderNew`, `auctionAnnounced`, `waterEmpty`, `helperHired`…) – zwykle z `farmId`.
Ważne zdarzenia (`IMPORTANT` w `main.js`) przerywają „Przewiń do…” i zwalniają grę do ×1. Drobne idą tylko do dymków (historia pod 🔔).
Widok i UI subskrybują je przez `sim.on(type | '*', fn)`; UI pokazuje okna tylko dla zdarzeń gracza albo całej wsi.
Kura znosi jajko tylko w gnieździe: symulacja ustala `animal.activity` (out → toNest → nesting → out), widok to odgrywa.
Zdarzenia losowe: definicje w `src/data/events.json`, logika w `src/sim/events/index.js`.

### Czas
Stały krok symulacji = **1 minuta gry** (`Simulation.step()`), niezależnie od FPS.
1 dzień gry = 240 s realnie przy ×1 (`balance.json → time`), prędkości pauza/×1/×2/×4/×8. Widok interpoluje (minuta + ułamek `acc`).
Kalendarz: rok = 4 pory × 10 dni (`time.daysPerSeason` – nie wpisuj 7/10/40 w kod), dzień 1 = poniedziałek wiosny (`calendarOf()` w `src/sim/time.js`). Targ: środa i sobota 6–13.

### Dane
Wszystkie liczby balansu w `src/data/*.json` (`balance`, `items`, `animals`, `breeds`, `buildings`, `villages`, `orders`, `stats`, `ai`). Nie wpisuj liczb gry w kod.
Każda cena przechodzi przez `getPrice(state, data, villageId, item)` w `src/sim/economy.js` – w etapie 2 zostanie podmieniona na rynek dynamiczny.

### Modele 3D
Tworzone wyłącznie przez `createModel(name, opts)` z `src/view/models/registry.js`.
Na razie proceduralne (low-poly, `flatShading`, paleta `src/view/palette.js`). Podmiana na `.glb` = `registerModel(name, fabryka)` w jednym miejscu.
Statyczne bryły scalaj (`view/merge.js`), dużo powtarzalnych obiektów → `InstancedMesh`.

### Zapis gry
`{ version, savedAt, state, ui }`. Zmiana struktury stanu → podbij `SAVE_VERSION` w `src/sim/state.js` i dopisz migrację w `src/sim/save.js`
(+ test w `tests/save.test.js`). Obecnie wersja 3; migracje 1→2→3 (zapis z etapu 2 dostaje działki, wodę/czystość, rasy, zamówienia).

## Konwencje
- Moduły ES, 2 spacje, średniki, pojedyncze cudzysłowy.
- Nazwy w kodzie po angielsku, komentarze i teksty po polsku.
- Kwoty zaokrąglaj `roundMoney()`.
- Przed commitem: `npm test`, `npm run sim`, `npm run build`.
- Paleta ciepła i miękka, bez czystej czerni. Gra ma wyglądać jak zabawkowa diorama i „żyć”.

## Plan etapów
1. **Podwórko** ✅ – kamera, teren, wieś, kurnik, kury z animacją, dzień/noc, zbiór jajek, karmienie, sklep, zapis.
2. **Targ i konkurencja** ✅ – targ z żywą ceną, sklep z limitem, pory roku, kogut/wylęg/starzenie, rozbudowa, zdarzenia losowe, Heniek i Grażyna, reputacja, PD i drzewko umiejętności, poziomy trudności, raport balansu (`docs/BALANS.md`).
3. **Grywalność, hodowla i większa mapa** ✅ – poprawki błędów (kury w kółko, zawieszanie, mróz wiosną), rok 4×10 dni, ×8 i „Przewiń do…”, woda/czystość, pomocnik, zamówienia, rasy i Księga kur, kolekcjoner, działki i licytacje, budowa na siatce, kompaktowy interfejs, statystyki (I).
4. Obora i pole – krowy, świnie, uprawy, własna pasza; docelowa oprawa graficzna (.glb).
5. Region – sąsiednie wsie z rynkami, transport, kontrakty, reputacja, bank i kredyt.
6. Potęga – pracownicy, maszyny, przetwórstwo, ranking gospodarzy, warunki zwycięstwa.
7. Multiplayer i wydanie.

Nie implementuj rzeczy z przyszłych etapów „przy okazji” – ale projektuj tak, by łatwo je dodać.

## Komendy
- `npm run dev` – gra lokalnie, `npm run build` – wersja produkcyjna (`base: /farmertycoon/`).
- `npm test` – Vitest, `npm run sim [-- --days N --seed S --runs 50 --difficulty hard --strategy careful|aggressive|breeder|orders]` – symulacja i raport balansu.
- W grze: F9 – panel testowy (przeskok czasu, pory roku, zdarzenia, rzadki wylęg) – **tylko** w `npm run dev` albo z `?debug=1` w adresie.
  Tam też działa strażnik zawieszeń (log, gdy krok symulacji/widoku trwa > 200 ms).
- Publikacja: push na `main` → `.github/workflows/deploy.yml` → GitHub Pages.
