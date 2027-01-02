# CLAUDE.md – zasady projektu „Kokoszkowo” (farmertycoon)

Lekki tycoon o polskiej wsi. **Od etapu 6a główną wersją jest Godot 4** (folder `godot/`, GDScript ze statycznym typowaniem,
bez C#; Windows, macOS, Android, iOS). Wersja przeglądarkowa (Three.js + Vite, `src/`) zostaje jako **wzorzec dla testu zgodności –
bez nowych funkcji**. Błąd w logice gry naprawiamy w obu wersjach i sprawdzamy `npm run parity`.
Autor nie jest programistą: kod pisze Claude. Komentarze najważniejszych miejsc **po polsku**, teksty w grze po polsku.
Na końcu każdego etapu: podsumowanie po polsku + instrukcja „dla nie-programisty”.

## Godot (etapy 6a i 6b) – szczegóły w `docs/GODOT.md`
- `godot/sim/` – logika 1:1 z `src/sim/` (klasy ze statycznymi funkcjami, bez węzłów i rysowania); tabela modułów i **pułapki tłumaczenia**
  (liczby zawsze `float`, `J.round`/`J.str`/`J.keys`/`J.sort`/`J.eq`/`J.atan2`, `d["k"] = v`, `undefined` vs `null`) w `docs/GODOT.md`.
  `godot/sim/js.gd` (`J`) odtwarza zachowanie JS co do bitu. Losowość tylko `SimRng` (mulberry32, stan w `state.rng`) w tej samej kolejności co JS.
- `godot/data/` – kopia `src/data/` (jedno źródło: `src/data`; `npm run sync-data`, test `tests/godotData.test.js` i CI).
- `godot/game/game.gd` – autoload `Game` (symulacja, `dispatch`, czas, zapis `user://zapis.json` w formacie z przeglądarki, import).
- `godot/view/` – widok 3D (etap 6b, przewodnik `docs/GODOT_WIDOK.md`): `GameView3D` (`view/world/game_view.gd`) + warstwy `view/layers/*_layer.gd`
  (`ViewLayer`: `setup/reset/sync/update/on_event/world_pos`), kamera `CameraRig` (mysz, dotyk, gładzik; palce bez ruchu > 1,5 s = „duchy”),
  `DayNight` (Forward+ na komputerze, Mobile na tablecie), klocki `view/kit` (`Geo`, `Mat` + `toy.gdshader`, `Parts`, `MeshKit.merge_static`, `Pal`, `VRand`),
  modele tylko przez `Models.create` (`view/models/*.gd`, `register_all`), krowa `.glb` wczytywana w czasie gry (`assets/models`).
  Nowe pliki widoku i okien bez `class_name` (preload) – bez `--import`. Efekty: `view.fx("sparkle", [...])`.
- `godot/ui/` – interfejs (przewodnik `docs/GODOT_UI.md`): `UIRoot` (HUD, okna, toasty, samouczek, zdarzenia), `UIWindows` (jedno okno, kolejka,
  zapamiętany rozmiar), okna `ui/panels/<nazwa>.gd` (`extends UIPanel`: `title/build/refresh`; nazwy i argumenty – rejestr w `GODOT_UI.md`),
  klocki `UIKit`, teksty `UITexts`, widżety `ui/widgets`. Pliki pomocnicze okien: `p1_…`–`p4_…`, `automation_section.gd`.
  Narzędzia F9: `game/debug_tools.gd` (`DebugTools.big_farm`, `all_branches`…). `godot/export_presets.cfg` – Windows/macOS/Android/iOS.
- **Wersja w przeglądarce** (`https://celif89.github.io/farmertycoon/godot/`, publikuje `deploy.yml` po pushu na `main`; stara gra zostaje pod `/farmertycoon/`):
  `npm run godot:web` (po `npm run build`), tryb Compatibility, `game/web_bridge.gd` (`WebBridge`: zapis przy zamknięciu karty, pliki, schowek),
  `web/shell.html`. Nowe emoji → `python3 scripts/web-fonts.py`; `Label3D` z `UITheme.font`; pliki w `assets/` z `.import` = `keep`. Zmiany wyglądu
  sprawdzaj w OBU trybach rysowania (Forward+ i `gl_compatibility`). Test: `scripts/godot-web-e2e.cjs`. Szczegóły w `docs/GODOT.md`.
- **Przestaw/Usuń** (6b.2, tylko Godot): `sim/relocate.gd` – `moveObject {id, plotId, x, z, rot}` (za darmo), `removeObject {id}` (zwrot `buildings.json → rebuild.refundShare`,
  zwierzęta do innego budynku albo kojca), `removal_info` dla pytania; przyciski `ui/object_tools.gd` w każdym oknie z `UIPanel.object_id()`. Nowy rodzaj budowli = działa od razu,
  jeśli jest w `farm.coops/buildings/beds/trees`. „Dobytek” na pasku: `ui/estate.gd`.
- **Okolica i fabuła** (6.1, tylko Godot, opis w `docs/GODOT.md`): `sim/region.gd` + `region.json` (wsie, ceny, pojazdy; `sendTrip`, `buyVehicle`, `setRoute`),
  `sim/story.gd` + `story.json` („Zeszyt dziadka”: rozdziały, wybory, nagrody przez `farm.mods`; `storyNext`, `setStory`). Działa tylko po
  `Simulation.enable_region()` (robi to `Game`) – parity, raport balansu i scenariusze bez niej. Okna `region`, `story`, `story_talk`, widok `trips_layer.gd`.
  Zasady fabuły: krótkie rozmowy z humorem, bez presji czasu, płeć gracza nieznana (formy neutralne), każdy rozdział pokazuje coś z rozgrywki, da się wyłączyć.
- **Zaufanie i umowy** (6.2, tylko Godot, opis w `docs/GODOT.md`): `sim/deals.gd` (zaufanie wsi 0–100, progi, rozliczanie dostaw), `sim/contracts.gd`
  (`signContract`, `declineOffer`, `cancelContract`), liczby w `region.json → trust, contract`; stały kurs sam wozi dostawy z umowy. Cele fabuły `contract`, `trust`, `trustAll`.
- **Bank** (6.3, tylko Godot, opis w `docs/GODOT.md`): `sim/bank.gd` + `bank.json` (`openAccount`, `takeLoan`, `repayLoan`, `payBill`), okno `bank`. Kredyt pomaga, a nie karze:
  raty same, nigdy debetu ani bankructwa, koszt widoczny przed podpisem. Cele fabuły `account`, `bill`, `contractAny`, `tour`.
- **Warsztaty i wyroby** (7.1, tylko Godot, opis w `docs/GODOT.md`): `sim/processing.gd` + `processing.json` (`startBatch`, `collectBatch`, `cancelBatch`, `setBatchPlan`),
  okno `workshop`, modele `view/models/workshops.gd`. Dane z `processing.json` są tylko w `SimData.full_data()` (włącza `enable_region`) – parity i raport balansu ich nie widzą.
  Cele fabuły `workshop`, `make`, `makeKinds`, `sellMade`; AGROMAX to przeciwnik z humorem (pani Sylwia jest miła, zła jest „centrala”).
- **AGROMAX** (7.2, tylko Godot, opis w `docs/GODOT.md`): `sim/agromax.gd` + `agromax.json` (`agroTasting`, `agroPosters`, `agroFest`, `setAgroWatch`), stan `farm.region.agro`,
  okno `agromax`, sklep `view/models/agromax.gd`. Klienci wsi 0–100 zmieniają tylko ceny zwykłych towarów we wsiach – nigdy wyrobów, umów, targu i skupu.
  Każdy ruch AGROMAX-u jest zapowiedziany i da się na niego odpowiedzieć; „Krysia pilnuje” = automatyzacja. Cele fabuły `agroOwn`, `agroStop`, `agroTasting`, `agroFest`.
- **Potęga** (7.3, tylko Godot, opis w `docs/GODOT.md`): `potega.json` + `sim/league.gd` (plebiscyt „Gospodarz Roku”, `joinLeague`, `farm.league`), `sim/manager.gd`
  (zarządca: `hireManager`, `fireManager`, `setManager`, działa tylko przez `dispatch` z `byManager`, nigdy nie robi długu), `sim/glory.gd` (cztery drogi = warunki zwycięstwa,
  gra toczy się dalej). Okna `league`, `manager`, `league_review`, `glory_won`, pomnik `view/models/monument.gd`. Nowa powtarzalna czynność = także obowiązek zarządcy.
  Cele fabuły `leagueJoin`, `leaguePoints`, `leagueWin`, `managerDays`, `glorySteps`.
- **Płynność** (opis w `docs/GODOT.md`): przewijanie w oknach tylko `SCROLL_MODE_RESERVE` (AUTO zawieszało grę), nic ciężkiego co klatkę, autozapis po kawałku;
  okna odświeżaj przez `part`/`row_list`/`set_rows(…, sig)` (buduje się tylko to, co zmienione i widoczne, po ~7 ms na klatkę), nie „wyczyść i zbuduj”; pomiar `ui_fuzz.gd -- perf=1`;
  po zmianach okien `tests/tools/ui_fuzz.gd`, po zmianach widoku `tests/tools/perf.gd -- big=1`.
- **Dymki i „?”** (opis w `docs/GODOT_UI.md`): wyszarzony przycisk zawsze mówi, czego brakuje – `UIKit.gate(przycisk, [Why.cash(…), Why.unlock(…), Why.when(…)])` (`ui/why.gd`), nigdy gołe `disabled = …`;
  kłódka `UIKit.lock_for`. Każde okno i budynek ma wyjaśnienie w 2–3 zdaniach w `ui/help_texts.gd` (pilnuje `tests/ui/test_help_tips.gd`). Test myszy i dotyku: `tests/tools/tips_e2e.gd`.
- **Powierzchnie**: rodzaj w alfie koloru – `Pal.tiles/planks/boards/plaster/brick`, wzór w `toy.gdshader`; łąka, drogi, trawa: osobne shadery w `view/world_parts`
  (opis w `docs/GODOT_WIDOK.md`).
- Testy: `npm run godot:test` (własny framework `godot/tests/test_case.gd`), `npm run parity` (35 przypadków × 80 dni, Godot = JS
  dzień po dniu, raport pierwszego różnego pola; złotych przebiegów nie zmieniamy pod Godota), `npm run godot:sim` (raport balansu = JS).
  Testy okien: `godot/tests/ui/` (w `npm run godot:test`). Wygląd: zrzuty `godot/tests/tools/shot.gd` (xvfb + Vulkan „lavapipe”, parametry
  pora roku/godzina/`big=1`), okna: `tests/ui/ui_shot.gd`; dotyk: `tests/tools/touch_e2e.gd`; trójkąty: `tests/tools/tri_report.gd`.
  CI: `.github/workflows/godot.yml`.

## Zasady gry (od etapu 5.1 – pilnuj ich w każdym kolejnym etapie)
- **Każda powtarzalna czynność ma ścieżkę automatyzacji.** Najpierw gracz robi ją ręcznie (zabawa i nauka), potem może ją
  przejąć sprzęt (`automation.json → devices`) albo pomocnik (rewir + zadania). Gra przechodzi od „rolnika” do „zarządcy”.
  Nowa czynność = wpis w `automation.json → routine.commands` (pomiar) + urządzenie lub zadanie pomocnika (`balance.json → helper.taskDefs`).
- **Każdy produkt ma pewny kanał zbytu.** Skup w miasteczku kupuje każdy towar i każde zwierzę, zawsze i bez limitu (taniej niż targ).
  Nowy towar = wpis `items.json → trade` (kategoria, skup, targ) – test `tests/trade.test.js` sprawdza cały katalog.
- **Pojemność jest twardym limitem.** Żaden budynek nie ma więcej zwierząt niż miejsc (także młode, ciąża rezerwuje miejsca);
  nadwyżka trafia do kojca `farm.holding`, nigdy nie „ściska się” w budynku. Test: `tests/capacity.test.js`.
- **Każdy towar na rynku działa tak samo** – jeden model ceny (`market.js`), jeden stragan (`stall.goods/prices/animals`),
  jedna tabela handlu w UI (`src/ui/panels/trade.js`). Żadnych osobnych ścieżek „tylko dla jajek”.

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
rasy i Księga kur: `src/sim/breeds.js` + `breeds.json`, pomocnicy: `farm.helpers` (kilku, grafik rano/po południu), statystyki i wykresy: `src/sim/stats.js`.
Etap 4 (`src/sim/farming/`): zagony `farm.beds` i łąki `farm.meadows` (`fields.js`), kolejka prac `farm.work` (`work.js`, ręcznie albo ciągnikiem),
pogoda `state.weather` z prognozą na 3 dni (`weather.js`), magazyny i śrutownik (`storage.js`), budynki `farm.buildings` (obora, chlewik, stodoła, spichlerz, piwniczka)
i zwierzęta `farm.livestock` (`livestock.js`), maszyny `farm.machines` (`machines.js`), miasteczko `state.town` – skup, zaopatrzenie, zlewnia (`town.js`),
dobowe tyknięcie (`tick.js`), polecenia etapu 4 (`farming/commands.js`). Dane: `crops`, `livestock`, `machines`, `weather`, `town`.
Etap 4.1 – ruch po ścieżkach (`src/sim/nav/`, czysty moduł wspólny dla symulacji, widoku i testów): graf dróg `map.json → roads`
(węzły, krawędzie, `gate_<działka>` przed każdą bramą; `roads.js` – Dijkstra), omijanie budynków i zagonów na podwórku (`yard.js`),
punkty zagrody: drzwi, wybieg, brama, postój ciągnika, wjazd na zagon (`sites.js`), trasy z wygładzonymi zakrętami i zwolnieniem na łukach
(`geom.js`, `routes.js`), trasy zwierząt (`animals.js`). Krowy i świnie: `farming/herd.js` – `a.place` (inside | pen | meadow) i `a.trip`
(start/koniec z długości trasy, gęsiego przez drzwi co `livestock.movement.passGapMin` minut). Ciągnik: `tractor.at`, `tractor.trip`
(powrót do bazy), zadanie maszynowe ma czas dojazdu `travelLeft` (`work.js`). Widok tylko odgrywa te trasy (`farmView.js`, `trafficView.js`).
Etap 5 – starty, nowe gałęzie, scenariusze:
- **Drzewko rozwoju** (`development.json`, logika w `progression.js`: `canBuyRung`, `rungDef`, `isUnlocked`): 7 gałęzi (drób, ogród, króliki, świnie, krowy, pasieka, sad),
  szczeble kupowane punktami rozwoju (`farm.development.owned/points`); odblokowania = `unlocks` szczebla. Piaskownica: `farm.unlockAll`.
- **Starty** (`starts.json`, `src/sim/starts.js`): kurnik / ogrodek / swinka / pasieka – `setup` (budynki, zwierzęta, grządki, ule), `tutorial`, `goals`, `cashBonus`,
  `aiRungs` (kolejność szczebli dla gracza-bota i botów z tym startem). Opcje `Simulation.newGame`: `start`, `code` (kod wsi), `rivals: classic | random`
  (`legacy` = stare boty z kurnikiem, tylko testy), `mode: free | scenario | sandbox`, `scenario`, `playSeed` (ta sama wieś, inna losowość), `sandboxCash`.
- **Generator świata** (`worldgen.js` + `worldgen.json`): kod wsi → `state.world` (gleba, teren, położenie, cechy działki `farm.features`: staw, łąka kwietna,
  stary sad, ruina; otoczenie – pożytki dla pszczół `world.forage`; wieś `world.village.houses` z charakterami i `scrapsHouses`; charakter roku). `describeWorld` – opis dla UI.
- **Gałęzie** (`src/sim/branches/`): `rabbits.js` (króliki w `farm.livestock`, species `rabbit`, role doe/buck/kit, klatka `hutch`), `apiary.js` (ule `farm.hives`
  w budynkach hive/beePavilion, matki, rójki `farm.swarm`, 6 miodów `farm.honeyTypes` z pożytków, poidło `farm.beeWater`, przegląd `calmUntil`),
  `orchard.js` (drzewa `farm.trees`), `village.js` (resztki od sąsiadów `farm.scraps` dom po domu, stoisko `farm.stand`, ślimaki), `commands.js` (polecenia gałęzi).
  Ogródek to grządki 2×2 m w `farm.beds` z `garden: true` (`crops.json → garden`, szklarnia `cover`). Dane: `rabbits.json`, `bees.json`, `orchard.json`.
- **Scenariusze** (`scenarios.json`, `src/sim/scenarios.js`): `state.scenario` (cele, kłosy, dług z ratami `debt.dues`, reguły: `allowedBranches`, `trust`,
  `festivals` – wymuszone święta), `scenarioTick`, `scenarioStatus`, `unlockedScenarios`, `forceScenarioEnd` (F9); zdarzenie `scenarioEnded {result, reason, stars}`.
- **Boty**: `src/sim/ai/branches.js` (ogródek, króliki, świnka, pasieka, sad, stoisko, konkursy) + `rungOrder` (szczeble ze startu, potem z profilu).
  Profil `allround` (ai.json) – gracz wszechstronny do raportu udziału miodu.
- Zamówienia gałęzi: `PRODUCE_ITEMS` (warzywa, owoce, miody, wosk, obornik króliczy) i `LIVESTOCK_ORDER_ITEMS` (`rabbit`, `fattener`) w `orders.js`.
Etap 5.1 – automatyzacja i rynek:
- **Pojemność** `capacity.js` (miejsca, rezerwacja na ciążę, `enforceCapacity` po wczytaniu i o północy), **kojec** `holding.js`
  (`farm.holding`, `holdingSell`/`holdingPlace`, `setBreeding` – „Oddziel samca”).
- **Handel** `goods.js` (katalog towarów z `items.json → trade`), `trade.js` (skup `skupSell`, stragan każdego towaru `marketList`/
  `marketSetPrice`/`marketWithdraw`, automatyczna sprzedaż nadwyżek `setAutoSell` – pomocnik za darmo, bez niego pośrednik z prowizją),
  wiersze tabeli handlu `tradeRows`.
- **Automatyka** `automation.js` + `automation.json`: urządzenia na miejscu (`coop.auto`, `b.auto`, `farm.auto.garden|field|apiary`),
  odblokowania ze szczebli drzewka (`development.json → unlocks`), opłata dzienna o północy (`spend(..., 'power')`), efekty przez
  `autoFactor` (pojemność karmnika/koryta, brud, chwasty, rójki) i polecenia maszynowe `deviceCommands` (`byMachine: true`).
  **Obchód** `farmRound` (od poz. 4; jedna akcja = wszystkie proste czynności poza rewirem pomocników; `byRound: true`),
  **ikony uwagi** `attentionList` (powód + polecenie jednym stuknięciem), **pomiar** `actionKind`/`countAction`/`routineShare`
  (`farm.actions`: rutyna vs decyzje dziennie i w latach; akcje pomocnika/maszyny/obchodu się nie liczą).
- **Pomocnicy** (`helpers.js`): `h.rewir` (miejsca z `workPlaces`), `h.tasks` (kolejność = ważność), `h.template` (`balance.json → helper.templates`),
  `h.hours` (rano/po południu/cały dzień, dniówka × `wageFactor`), budżet minut (`helperCapacity`, `helperLoad`), raport dnia `h.report`/`h.lastReport`
  + zdarzenie `helperReport` (powody: noTime, noFeed, noSkill, noSuit, noCash), `h.trade` (zasady handlowe), `h.doing` (gdzie właśnie pracował – dla widoku).
  Nowe miejsca typu z szablonu same trafiają do rewiru (`syncHelperPlaces`). Boty: `src/sim/ai/automation.js` (obchód, zakup urządzeń).
- Polecenia 5.1: `skupSell`, `marketList`/`marketSetPrice`/`marketWithdraw` (z `item`), `setAutoSell`, `holdingSell`, `holdingPlace`, `setBreeding`,
  `buyDevice {placeId, device}`, `farmRound`, `setHelperTasks {name, template, tasks, rewir, hours, trade, buyFeed}`.
- Symulacja startów i scenariuszy: `scripts/sim-starts.js` (`npm run sim -- --start all --scenario all --runs 50`, `--worlds 200`).

### Polecenia (commands)
Każda akcja to obiekt **z `farmId`**, np. `{ type: 'collectEggs', farmId, coopId }`, `{ type: 'sell', farmId, place: 'shop', item: 'egg', qty }`,
`{ type: 'marketList', farmId, qty, price? }`, `{ type: 'buyHen', farmId }`, `{ type: 'learnSkill', farmId, skillId }`,
`refillWater`, `cleanCoop`, `acceptOrder`/`fulfillOrder`, `hireHelper`, `buildCoop` (`plotId, pos, rot`), `buyPlot`/`bidPlot`, `collectorBuy`/`collectorSell`, `moveAnimal`.
Etap 4: `layoutField`, `fieldWork` (`bedIds, action: plow|sow|fertilize|weed|harvest, method: hand|machine`), `cancelWork`, `setMeadow`, `mow`, `rentCombine`, `buyInsurance`,
`build` (`kind, plotId, x, z, rot`), `upgradeBuilding`, `buyLivestock`, `sellLivestock`, `feedTrough`, `waterBuilding`, `cleanBuilding`, `milk`, `breedAnimal`, `vetLivestock`,
`moveLivestock`, `setDairyReserve`, `millFeed`, `buyMachine`, `repairTractor`, `buy`/`sell` z `place: 'town'`, `setHelperTasks`, `setHelperWage`, `fireHelper`.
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
`rareHatched`, `orderNew`, `auctionAnnounced`, `waterEmpty`, `helperHired`, etap 4: `fieldWorkDone`, `cropReady`, `cropLost`, `weatherChanged`, `weatherDamage`,
`tractorBroken`, `milkCollected`, `calfBorn`, `pigletsBorn`, `buildingBuilt`, `livestockBought`…) – zwykle z `farmId`.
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
Etap 4: modele w `src/view/models/farm.js` (budynki gospodarskie, krowa, świnia, ciągnik, bańki, wóz ze zlewni, miasteczko), widok w `src/view/farmView.js`
(zagony dopasowane do terenu, rośliny/trawa/siano jako instancje przebudowywane tylko po zmianie „podpisu”, zwierzęta z daleka bez animacji, pogoda).
Pojazdy (ciągnik z przyczepą, wóz ze zlewni, busik kolekcjonera i hurtownika) – `src/view/trafficView.js`: prawy pas, ustępowanie, kurz latem, błoto po deszczu.
Mróz w kurniku = szron i sople na dachu (`userData.frost` w modelu kurnika).
**Modele z plików .glb** (pierwszy: krowa `public/models/krowa.glb`): wpis w `src/data/models.json` (plik, skala, nazwy klipów, `walkSpeed`),
loader `src/view/assets/models.js` (wczytuje raz przed startem gry przez `preloadModels`, ścieżka przez `import.meta.env.BASE_URL`,
klony przez `SkeletonUtils.clone`, materiały → Lambert, cienie), animacje `src/view/assets/animator.js` (`ModelAnimator`: mikser na sztukę,
`crossFadeTo`, krok chodu = prędkość / `walkSpeed`, czas gry), fabryka `src/view/models/glbAnimals.js` (kolory ras) zarejestrowana w `farm.js`
jako `registerModel('cow', (o) => makeGlbCow(o) ?? makeCow(o))` – brak pliku = model z brył i ostrzeżenie w konsoli. Test: `tests/models.test.js`.

### Zapis gry
`{ version, savedAt, state, ui }`. Zmiana struktury stanu → podbij `SAVE_VERSION` w `src/sim/state.js` i dopisz migrację w `src/sim/save.js`
(+ test w `tests/save.test.js`). Obecnie wersja 8; migracje 1→2→3→4→5→6→7→8 (zapis z etapu 2 dostaje działki, wodę/czystość, rasy, zamówienia;
z etapu 3 – pole, budynki, maszyny, pogodę, miasteczko i listę pomocników; test w `tests/stage4.test.js`;
z etapu 4 – miejsce zwierząt `place`/`trip`, pozycję ciągnika i czas dojazdu; test w `tests/save.test.js`;
z etapu 4.2 – drzewko rozwoju zamiast drabiny poziomów i pola etapu 5; z etapu 5 (v7) – kojec i pola 5.1, przepełnione budynki naprawia `enforceCapacity`;
v8 – stragan dla każdego towaru, automatyczna sprzedaż, pomocnicy z grafiku rano/po południu → godziny, zadania i rewir (`normalizeHelper`); test w `tests/automation.test.js`).

### Tablet
Gra działa na tablecie (dotyk): `cameraController.js` – jeden palec przesuwa (próg 12 px – krótsze dotknięcie to stuknięcie), dwa palce: szczypanie (zoom),
przesuwanie, skręt (obrót); przytrzymanie palca (`LONG_PRESS_MS`) = podpowiedź (`onLongPress` → `Game.showPressTip`); `dragHook` – palcem po podglądzie budowy
przesuwa się budynek, nie mapa. **Palce na liście `touches` nie mogą „wisieć”** (błąd z etapu 4.2: brak `pointerup` po geście systemowym → każde stuknięcie
było szczypaniem i nic nie dało się kliknąć): pierwszy palec nowego dotyku (`isPrimary`) oraz `visibilitychange`/`blur`/`pagehide` wołają `resetGestures()`.
**Strażnik stuknięć** (`src/ui/tapGuard.js`, po zgłoszeniu z etapu 5 „okno wyskoczyło i dotyk się zawiesił”): krótkie stuknięcie bez kliknięcia (`click` nie przyszedł w 350 ms)
→ sam naciska przycisk albo mapę pod palcem (spóźnione prawdziwe kliknięcie jest wtedy pomijane); dwa stuknięcia „w nic” (nieznana warstwa) w 8 s → odblokowanie
(gesty, `sweep()`, zasłona dostaje `pointer-events: none`). Okno nie odświeża się, gdy palec jest na nim (`WindowManager.pressed`). Dziennik: `kokoszkowo.touchlog`,
w grze Menu → 🩺 Dziennik problemów (kopiuj i wyślij; jest tam też wersja gry `__BUILD_ID__` z `vite.config.js`). Zacięcia > 2 s i błędy gry (`Game.logError`: komunikat + kilka linijek stosu) też trafiają do dziennika. Test: `npm run e2e` (zgubione kliknięcie, zasłona).
`lastPointerType` mówi, czy gracz używa palca. Klasa `body.touch` (przyciski ok. 44 px, przyciski kamery `.touch-only` w lewym dolnym rogu).
Budowa na dotyku: stuknięcie stawia podgląd pod palcem (`view.touchGhost`), przeciąganie go przesuwa, przyciski Obróć / Postaw / Anuluj (`.place-hint` w `<body>`).
Menu: jakość grafiki (`setQuality`), wielkość interfejsu (`--ui-scale`, CSS zoom) i pełny ekran; zapis przy `visibilitychange` i `pagehide`;
`public/manifest.webmanifest` + ikony – „Dodaj do ekranu początkowego”. Każda funkcja dostępna klawiszem musi mieć też przycisk (I 📊, K ⭐, B 🔨, P 🌾, G 🏡, M 🏘️, O 📜).

### Interfejs etapu 5
- **Ekran nowej gry** `src/ui/panels/newgame.js` → `Game.startNewGame({ mode, start, code, difficulty, customDifficulty, rivals, scenario, sandboxCash })`
  (stara sygnatura `(level, custom)` też działa). Kod wsi: `normalizeCode`, opis świata `describeWorld`, „Losuj” i „Kopiuj”.
- **Samouczek** (`src/ui/tutorial.js`) – kroki ze `starts.json → starts[start].tutorial`; kotwice rozwiązuje `Game.resolveAnchor`
  (`playerCoop`, `playerHives`, `player<Kind>` → id budynku; widok zna też id drzew/grządek, `'scraps'`, `'hive'`, `'swarm'`). W scenariuszu i piaskownicy pominięty.
- **Scenariusze** `src/ui/panels/scenario.js`: rozmowa na start (`scenarioIntroPanel`), żeton w HUD (dni, cele, rata) → okno celów (`openScenario`, spłata `payDebt`),
  ekran końca z kłosami (`scenarioEndPanel`, zdarzenie `scenarioEnded` jest w `IMPORTANT`), „Spróbuj jeszcze raz” = nowy `playSeed`.
- **Zapisy** (`src/ui/storage.js`): `kokoszkowo.save.v1` – zwykła gra i scenariusz (stary klucz, stare zapisy działają), `kokoszkowo.save.sandbox` – piaskownica,
  `kokoszkowo.saveinfo.<slot>`, `kokoszkowo.slot` (ostatni slot), postęp scenariuszy osobno: `kokoszkowo.scenarios` (`{ [id]: { stars, wins, tries } }`).
- **Okna gałęzi**: `src/ui/panels/{garden,rabbits,apiary,orchard,stand,feature}.js`, akcje w `src/ui/branchActions.js`, dymki i podpowiedzi w `src/ui/branchWorld.js`;
  zagroda świnki – `barn.js`. Szybkie przyciski HUD 🥕 🐇 🐷 🐝 🍎 🧺 pokazują się, gdy gracz ma daną gałąź; budowa – zakładka „🌱 Zagroda i ogród” w `build.js`.
  Statystyki: zakładki Ogród / Króliki / Pasieka / Sad (`stats.json`), Księga: Króliki, Pszczoły (matki), Miody. `tests/uiTexts.test.js` pilnuje tekstów błędów.
- **Widok gałęzi** `src/view/branchesView.js` (króliki z animacją, drzewa wg pory roku, cechy działki, resztki przy domach, rój, pszczoły jako jedne cząsteczki na wieś);
  budynki i grządki w `farmView.js`. Wybór obiektu (`userData.pick`): `building`, `bed`, `tree`, `feature`, `scraps {houseId}`, `swarm`, `beast`.
- **F9** (etap 5): nowa gra z każdym startem, przewiń do wiosny / rójki / miodobrania, rójka teraz (`debugSwarm`), szerszenie, młode króliki (`debugKits`),
  odblokuj całe drzewko, pokaż kod i ziarno świata, wygraj / przegraj scenariusz (`debugScenarioEnd`).

### Interfejs etapu 5.1
- **Okno pomocników** `src/ui/panels/helper.js`: karta na pomocnika – godziny, szablony, zadania przeciągane za ☰ (`src/ui/sortable.js`, Pointer Events:
  mysz i palec; są też strzałki ↑ ↓), rewir (przełączniki miejsc), pasek obciążenia, raport dnia, handel. Wszystko przez `setHelperTasks`.
- **Automatyka**: `src/ui/panels/automation.js → deviceSection(game, placeId)` w oknach kurnika, obory/chlewika, królików, ogródka, pola, pasieki.
- **Obchód i uwaga**: przycisk 🚶 w HUD (pulsuje, gdy coś czeka), ❗N – filtr mapy; `src/ui/attention.js` (`AttentionLayer`, warstwa `#attention` –
  KLIKALNA, osobna od `#fx`) pokazuje ikony nad budynkami (`view.screenPos(placeId)`), stuknięcie = polecenie z `attentionList` albo okno budynku.
- **Pomocnik na mapie**: `gameView.helperDuties` (co 0,5 s, z `helperNow`) → `HelperActor` w `villagersView.js` chodzi po rewirze, nad głową emoji zadania
  (`makeIconSprite` w `sprites.js`, jedna tekstura na znak).
- **Handel**: `src/ui/panels/trade.js → tradeTable` (targ i skup): kategorie, wyszukiwarka, sortowanie, miniwykres 14 dni, własna cena, ilość, auto-sprzedaż.
- **Okna**: pamiętają położenie i rozmiar (`kokoszkowo.windows`), rozmiar przeciągnięciem prawej/dolnej krawędzi lub rogu (`resizeHandle` w `windows.js`,
  dwuklik w róg = domyślny); Menu → Okna: **Kompaktowe/Normalne** (`body.dense`, `Game.setDensity`, `kokoszkowo.density`; domyślnie kompaktowe na dużym
  ekranie z myszą) i „Przywróć układ okien”. Na dużym ekranie okna do ~88% szerokości, sekcje w kolumnach (grid w CSS, `.split` – dwie kolumny).
  Tabele (`.stats-table`, tabela handlu) na wąskim ekranie przewijają się w poziomie z przyklejoną pierwszą kolumną.
- Statystyki → Ogólne: „Rutyna i decyzje” (7 dni, lata, wykres).

### Okna, warstwy efektów i błędy (etap 4.2)
- `src/ui/windows.js` – **jeden** menedżer okien: jedno okno naraz (`current`), jedna kolejka (`enqueue(factory, isValid)` / `showNext()`; `Game.queueEvent` tylko ją woła).
  Okno zawsze w całości na ekranie (`fit()` po otwarciu, przeciągnięciu, obrocie i co 0,2 s w `sweep()`), × zawsze widoczny, przewija się tylko treść.
  Zamykanie: ×, Esc, stuknięcie w puste miejsce mapy. Żadnych liczników „otwartych modali” – blokada (`blocking`) wynika z otwartego okna; `sweep()` usuwa osierocone warstwy.
- Warstwy efektów (`#fx`, `#toasts`, `#tooltip`: piórka, monety, dymki, toasty) mają zawsze `pointer-events: none` – nie wkładaj tam niczego klikalnego.
- Globalna obsługa błędów (`Game.reportError`): wyjątek w UI/pętli → zapis gry + toast „Coś poszło nie tak – zapisano grę”, reset gestów, sprzątanie okien.
- **Świat zawsze się rysuje** (błąd z tabletu po etapie 5: samo niebo, także po odświeżeniu): `GameView.update` liczy każdą część w osłonie `guard(part, fn)`
  (kamera, niebo, kury, ludzie, gospodarstwo, gałęzie, pojazdy, kurniki…; także `reset`/`syncAll`), a `renderer.render` jest w `finally`.
  Pierwszy błąd części → `view.onPartError` → dziennik + toast. Kroki symulacji w `Game.stepSim` (w osłonie – błąd symulacji nie blokuje rysowania).
  Słuchacze zdarzeń: `Simulation.onListenerError` (ustawia `startFrom`) – wyjątek w reakcji UI/widoku na zdarzenie nie przerywa minuty gry
  (bez niego, w testach i `npm run sim`, błąd leci dalej; test `tests/robust.test.js`). Kamera z NaN wraca do widoku startowego (`onLost`).
  Build ma mapy źródeł (`sourcemap: 'hidden'`) – miejsce błędu z dziennika da się przełożyć na linię kodu.
  Przyczyna tamtego błędu: lis (`Effects.foxRun`) to grupa brył bez `material` – cząsteczki z modelu `createModel` dają `spawn(..., { ownMaterial: false })`.
- **Pamięć karty graficznej** (błąd z Safari: „shaderSource must be an instance of WebGLShader” = przeglądarka odebrała grafikę, bo z każdym dniem
  przybywało brył i tekstur): obiekt zdejmowany ze sceny na dobre → `removeAndDispose(scene, obj)` z `src/view/dispose.js` (zwalnia bryły i `CanvasTexture`;
  bryły wspólne mają `geometry.userData.shared = true` – wzór królika `makeRabbitShared`, modele .glb; bryły duszków nie są ruszane). Nie pisz gołego `scene.remove`
  dla obiektów, które już nie wrócą. Pomiar: `renderer.info.memory` (Menu → 🩺 pokazuje „Grafika: brył…, tekstur…”) – przez kolejne dni gry ma stać w miejscu.
- **Utrata grafiki** (`webglcontextlost`): `GameView.contextLost` (render pomijany), `Game.onGraphicsLost` – zapis, dziennik, po 3 s `view.loseExt.restoreContext()`
  (rozszerzenie pobrane zawczasu), po 10 s bez grafiki `reloadForGraphics()` – zapis, jakość o stopień niżej, odświeżenie (najwyżej 2 razy na 10 minut).
  Pętla gry zamawia następną klatkę na początku (`frame` → `frameBody`), więc wyjątek jej nie zatrzyma. Zepsute okno (`openPanel`/`refresh`) jest zamykane.
- Test dotyku: `npm run e2e` (`scripts/tablet-e2e.cjs`, Playwright, iPad i Galaxy Tab w pionie i poziomie) – awanse 2–10 i stukanie po każdym.

## Konwencje
- Moduły ES, 2 spacje, średniki, pojedyncze cudzysłowy.
- Nazwy w kodzie po angielsku, komentarze i teksty po polsku.
- Kwoty zaokrąglaj `roundMoney()`.
- Przed commitem: `npm test`, `npm run sim`, `npm run build`; przy zmianach logiki także `npm run godot:test` i `npm run parity`.
- Paleta ciepła i miękka, bez czystej czerni. Gra ma wyglądać jak zabawkowa diorama i „żyć”.

## Plan etapów
1. **Podwórko** ✅ – kamera, teren, wieś, kurnik, kury z animacją, dzień/noc, zbiór jajek, karmienie, sklep, zapis.
2. **Targ i konkurencja** ✅ – targ z żywą ceną, sklep z limitem, pory roku, kogut/wylęg/starzenie, rozbudowa, zdarzenia losowe, Heniek i Grażyna, reputacja, PD i drzewko umiejętności, poziomy trudności, raport balansu (`docs/BALANS.md`).
3. **Grywalność, hodowla i większa mapa** ✅ – poprawki błędów (kury w kółko, zawieszanie, mróz wiosną), rok 4×10 dni, ×8 i „Przewiń do…”, woda/czystość, pomocnik, zamówienia, rasy i Księga kur, kolekcjoner, działki i licytacje, budowa na siatce, kompaktowy interfejs, statystyki (I).
4. **Pole i obora** ✅ – zagony i łąki, prace ręczne i ciągnikiem, pogoda z prognozą i ubezpieczeniem, magazyny i śrutownik, obora (dojenie, zlewnia, cielęta), chlewik (tucz, maciory),
   maszyny i mechanik, miasteczko, kilku pomocników z grafikiem, nowe zdarzenia, boty: Heniek – zboże i świnie, Grażyna – krowy; raport strategii farmer/dairy/mixed w `docs/BALANS.md`.
   (Docelowa oprawa graficzna .glb – jeszcze nie; modele dalej proceduralne.)
   **4.1 poprawki** ✅ – krowy i świnie chodzą ścieżkami (drzwi, wybieg, brama, łąka), sieć dróg i pojazdy po drogach, balans na 50 przebiegach,
   40 kur w F9, licznik FPS (`?debug=1`), szron na dachu kurnika, lista `docs/TESTY_GRACZA.md`.
   **4.2 tablet** ✅ – naprawa „nic nie da się kliknąć” (zawieszony palec w kamerze), menedżer okien z kolejką, warstwy efektów bez dotyku,
   globalna obsługa błędów, przytrzymanie = podpowiedź, budowa pod palcem, przyciski 44 px, test `npm run e2e`.
5. **Starty, króliki, pasieka, scenariusze** ✅ – drzewko rozwoju (7 gałęzi) zamiast drabiny, ekran nowej gry (tryb, 4 starty, kod wsi, trudność, konkurenci),
   ogródek i króliki, start ze świnką (resztki od sąsiadów), pasieka (6 miodów, rójki, matki, przegląd, poidło), sad, stoisko, generator świata z kodu wsi,
   5 scenariuszy z kłosami i piaskownica, boty w nowych gałęziach, zamówienia gałęzi, raport `--start/--scenario/--worlds` w `docs/BALANS.md`.
   **5.1 automatyzacja i rynek** ✅ – twarda pojemność (błąd 26 królików w klatce na 6) i kojec, skup każdego towaru i zwierzęcia, targ dla wszystkich
   towarów (tabela z filtrami i miniwykresami, własna cena, auto-sprzedaż nadwyżek), sprzęt automatyzujący, pomocnicy z rewirem/zadaniami/raportem,
   obchód gospodarza i ikony uwagi, pomiar rutyny (< 30% w 2. roku), szersze okna z zapamiętanym rozmiarem i tryb kompaktowy.
6a. **Godot – fundament** ✅ – projekt Godota 4, cała logika `src/sim` przeniesiona 1:1 do `godot/sim`, test zgodności 35/35 (100%),
   dane z jednego źródła, zapis i import z przeglądarki, podgląd 2D, testy i raport balansu w Godocie, CI, eksport na 4 platformy.
6b. **Godot – widok 3D i interfejs** ✅ – świat 3D ładniejszy niż w przeglądarce (miękkie cienie, SSAO, poświata okien, mgła, tilt-shift,
   woda stawu, śnieg i liście w shaderach, chmury z cieniem, świetliki), wszystkie warstwy (wieś, kurniki i kury, gospodarstwo z krową .glb,
   gałęzie, ludzie, pomocnicy, pojazdy), HUD, menedżer okien i ~40 okien gry, samouczek, F9, tryb budowy pod palcem, test dotyku.
   **6b.1 przeglądarka i grafika** ✅ – gra Godota pod `/farmertycoon/godot/` z automatyczną publikacją, dachówki/deski/tynk, łąka i drogi bez „mozaiki”,
   nowe drzewa i trawa, łagodniejsze światło i zima. (Autor wybrał: tylko przeglądarka, bez wydań na Maca/Windows.)
   **6b.2 wygoda i płynność** ✅ – naprawione zawieszanie po zmianie rozmiaru okna, obrót kółkiem myszy, dobytek na pasku, przestawianie i usuwanie budowli.
6. Region i fabuła „Spadek po dziadku” (tylko Godot, publikowane po kawałku):
   **6.1 okolica i zeszyt dziadka** ✅ – mapa 4 wsi z własnymi cenami, rower/wóz/busik, zakupy w drodze powrotnej, stały kurs z woźnicą, 6 rozdziałów fabuły.
   **6.2 umowy i zaufanie** ✅ – zaufanie czterech wsi z progami i premiami, umowy na dostawy, 6 rozdziałów o Spółce Pięciu Wsi (AGROMAX, list z banku).
   **6.3 bank i ostatnia kartka** ✅ – konto, kredyt w ratach, zaufanie banku, 6 ostatnich rozdziałów „Spadku po dziadku” (dług za most, spiżarnia, pan Dariusz).
7. Potęga (tylko Godot, publikowane po kawałku):
   **7.1 warsztaty i własne wyroby** ✅ – kuchnia przetworów, piekarnia i serowarnia, 18 wyrobów, „Powtarzaj” i budzik z wózkiem, 6 rozdziałów o otwarciu AGROMAX-u.
   **7.2 AGROMAX** ✅ – wielki sklep przy rozstaju dróg podbiera klientów wsiom (gazetka, darmowy autobus), degustacje, plakaty, festyn, Krysia pilnuje, 6 rozdziałów z dyrektorem Norbertem.
   **7.3 potęga** ✅ – plebiscyt „Gospodarz Roku” z komisją co porę roku, zarządca z obowiązkami i raportem, cztery drogi do potęgi (zwycięstwa), pomnik, 6 rozdziałów finału.
8. Multiplayer i wydanie.

Nie implementuj rzeczy z przyszłych etapów „przy okazji” – ale projektuj tak, by łatwo je dodać.

## Komendy
- Godot: otwórz `godot/project.godot`, F5. `npm run godot:test`, `npm run parity [-- --case X --jobs 4 --fresh]`, `npm run godot:sim`,
  `npm run sync-data` (po zmianie `src/data`). Skrypty szukają Godota w `$GODOT`, w PATH i w `/Applications/Godot.app`.
- `npm run godot:web` – gra Godota do przeglądarki (`dist/godot/`).
- `npm run dev` – gra lokalnie (wersja wzorcowa JS), `npm run build` – wersja produkcyjna (`base: /farmertycoon/`).
- `npm run e2e` – test dotyku w Playwright (tablety; sam startuje serwer Vite; nie jest w CI).
- `npm test` – Vitest, `npm run sim [-- --days N --seed S --runs 50 --difficulty hard --strategy careful|aggressive|breeder|orders|farmer|dairy|mixed|all]` – symulacja i raport balansu.
- `npm run sim -- --start all --scenario all --runs 50` – starty i scenariusze etapu 5; `--worlds 200` – 200 wsi × 4 starty (poziom 5 w pierwszym roku).
- W grze: F9 – panel testowy (przeskok czasu, pory roku, zdarzenia, rzadki wylęg; etap 4: odblokuj pole i oborę, daj ciągnik, wzrost upraw, żniwa, burza/susza/grad,
  krowa rodzi, „Rozbudowane gospodarstwo” do testu wydajności) – **tylko** w `npm run dev` albo z `?debug=1` w adresie.
  Tam też działa strażnik zawieszeń (log, gdy krok symulacji/widoku trwa > 200 ms) i licznik FPS na dole ekranu.
- `docs/TESTY_GRACZA.md` – lista testów dla nie-programisty (nowa gra bez F9). Testy ruchu i dróg: `tests/nav.test.js`.
- Publikacja: push na `main` → `.github/workflows/deploy.yml` → GitHub Pages.
