# Interfejs w Godocie (etap 6b) – przewodnik

Interfejs Godota to przeniesiony `src/ui/` (HTML/CSS) i część `src/main.js` (spinanie zdarzeń, zapis, błędy).
Teksty **po polsku, skopiowane z JS** (`src/ui/texts.js` → `godot/ui/texts.gd`). Wygląd ma być ładniejszy niż w przeglądarce:
zaokrąglone ramki, miękkie cienie, stany najechania i wciśnięcia, płynne animacje (tween), czcionka Nunito (licencja OFL
w `godot/ui/fonts/OFL.txt`), emoji z `EmojiWeb.ttf` i `SymbolsWeb.ttf` (ta sama czcionka wszędzie).

## Zasady
- Interfejs **nie zmienia stanu gry**. Każda akcja gracza = polecenie: `ui.dispatch({...})` albo `UIPanel.dispatch/action`
  (te same polecenia co w JS; `farmId` gracza dopisuje `Game.dispatch`). Błąd → czerwony toast z tekstem z `UITexts.ERRORS`.
- Stan czytamy z `Game.sim.state` (w oknie: `state`, `data`, `player`). Liczby balansu tylko z `Game.data`.
- GDScript ze statycznym typowaniem, nazwy po angielsku, komentarze po polsku.
- `class_name` mają tylko: `UIRoot`, `UIWindows`, `UIPanel`, `UIKit`, `UITheme`, `UITexts`. Nowe pliki (okna, widżety)
  **bez `class_name`** – wczytywane po ścieżce lub przez `preload`. Wtedy nie trzeba odświeżać pamięci klas (`godot --import`).
- Okno = plik `godot/ui/panels/<nazwa>.gd`. Brak pliku → toast „🚧 … – okno w budowie” (gra działa dalej).
- Rozmiary w px logicznych (Godot: `canvas_items`), skala interfejsu = `content_scale_factor` (Menu → Wielkość interfejsu).
- Na dotyku (`ui.touch`) przyciski mają co najmniej ~44 px – motyw sam to robi (`UITheme.build({touch})`).

## Pliki
| Plik | Co robi | JS |
|---|---|---|
| `ui/ui_root.gd` (`UIRoot`) | korzeń interfejsu (w `main.tscn` pod `CanvasLayer` „UI”); spina HUD, okna, toasty, efekty, samouczek, zdarzenia gry, zapis, błędy | `main.js`, `ui/index.js` |
| `ui/theme.gd` (`UITheme`) | motyw: kolory, czcionki, style (warianty typu – lista niżej) | `style.css` |
| `ui/settings.gd` | ustawienia interfejsu w `user://ui.json` (skala, gęstość, jakość, położenie okien, ostatni slot) | `localStorage kokoszkowo.*` |
| `ui/texts.gd` (`UITexts`) | teksty błędów, nazwy towarów, `zl()`, `plural()`, `bb()`, `error_text()`, `animal_status()` | `ui/texts.js` |
| `ui/kit.gd` (`UIKit`) | klocki: sekcje, wiersze, przyciski, paski, karty, wykresy, tabela | `ui/dom.js` |
| `ui/panel.gd` (`UIPanel`) | klasa bazowa okna | `{ kind, title, body, refresh }` |
| `ui/windows.gd` (`UIWindows`) | menedżer okien: jedno okno naraz, kolejka, dopasowanie do ekranu, zapamiętany rozmiar | `ui/windows.js` |
| `ui/window_frame.gd` | ramka okna: tytuł, ×, przewijana treść, uchwyty zmiany rozmiaru, przeciąganie | `windows.js` |
| `ui/estate.gd` | „dobytek” – lista zwierząt i zapasów do 2. rzędu górnego paska (nadmiar pod „+N”) | – |
| `ui/object_tools.gd` | „📍 Przestaw / 🗑️ Usuń”: pasek na dole okna każdej rzeczy (`UIPanel.object_id()`), lista w Budowie; `BuildMode.enter_move` | – |
| `ui/hud.gd` | pasek górny, „📌 Na dziś”, dzwonek 🔔, menu przewijania ⏭, przyciski kamery | `ui/hud.js` |
| `ui/toasts.gd` | komunikaty w prawym dolnym rogu + historia (dzwonek) | `ui/toasts.js` |
| `ui/tooltip.gd` | dymek podpowiedzi (BBCode) | `#tooltip` |
| `ui/feedback.gd` | lecące jajka i monety, unoszące się napisy, dymki mowy, konfetti (jeden `_draw`, bez klikania) | `ui/feedback.js` |
| `ui/attention.gd` | ikony uwagi nad budynkami (klikalne) + filtr ❗ | `ui/attention.js` |
| `ui/tutorial.gd` | samouczek: dymek ze strzałką, kroki ze `starts.json` | `ui/tutorial.js` |
| `ui/game_events.gd` | reakcje na zdarzenia symulacji (okna, toasty, efekty, przerwanie przewijania) i kliknięcia w świat | `main.js → onSimEvent, onWorldClick`, `branchWorld.js` |
| `ui/world_tips.gd` | podpowiedzi po najechaniu na obiekt świata | `tooltipFor`, `branchTooltip` |
| `ui/branch_actions.gd` | miodobranie, łapanie roju, resztki, remont ruiny | `ui/branchActions.js` |
| `ui/world_text.gd` | opis wsi z kodu, kłosy, kopiowanie do schowka | `newgame.js` (części) |
| `ui/error_logger.gd` | łapie błędy skryptów (`push_error`, SCRIPT ERROR) → dziennik problemów + toast | `Game.reportError` |
| `ui/debug_helpers.gd` | dodatkowe przyciski F9 (uzupełnia `game/debug_tools.gd`) | `ui/debug.js` |
| `ui/panels/*.gd` | okna (lista niżej) | `ui/panels/*.js` |
| `ui/widgets/*.gd` | `card`, `badge`, `tabs`, `columns`, `chart`, `sparkline`, `price_chart`, `sortable_list`, `table`, `dashed_sep` | – |
| `tests/ui/` | testy interfejsu i narzędzie do zrzutów ekranu | – |

## Okno (UIPanel) – jak dodać
```gdscript
extends UIPanel   # plik res://ui/panels/coop.gd

var eggs: Label

func title() -> String:
	return "🐔 " + str(SimState.find_coop(player, args.id).get("name", "Kurnik"))

func build(b: VBoxContainer) -> void:
	var s := section("🥚 Gniazda")
	eggs = kv(s, "Jajka w gniazdach:", "0")
	var row := buttons(s)
	row.add_child(action("🧺 Zbierz jajka", {"type": "collectEggs", "coopId": args.id}, "primary"))

func refresh() -> void:
	var c := SimState.find_coop(player, args.id)
	UIKit.set_text(eggs, str(int(c.get("eggs", 0.0))))
```
Otwieranie: `UIRoot.instance.open_panel("coop", {"id": "coop1"})` (albo `ui.open_panel` z innego okna).

**Do nadpisania**
| Funkcja | Domyślnie | Znaczenie |
|---|---|---|
| `title() -> String` | nazwa | tytuł z emoji |
| `build(body)` | – | buduje treść **raz** |
| `refresh()` | – | ~4×/s i po każdym poleceniu; zmieniaj teksty i stany, nie przebudowuj wszystkiego (nie woła się, gdy palec/mysz jest wciśnięta na oknie) |
| `modal() -> bool` | `false` | bez ×, Esc nie zamyka, zasłania mapę |
| `width() -> float` | 440 | domyślna szerokość (gracz może zmienić – zapamiętane) |
| `wide() -> bool` | `false` | szerokie okno (~88% ekranu, do 1120 px) |
| `kind() -> String` | nazwa[:id] | do `windows.is_open`, przełączania i samouczka (`panelOpened`) |
| `layout_key() -> String` | nazwa | klucz zapamiętanego położenia i rozmiaru |
| `on_open()`, `on_close()` | – | po otwarciu / zamknięciu |

**Pomocnicze** (w oknie): `ui`, `args`, `panel_name`, `body`, `frame`, właściwości `state`, `data`, `player`;
`dispatch(cmd)`, `close()`, `toast(text, kind)`, `section(nagłówek, parent)`, `kv(parent, klucz, wartość) -> Label`,
`buttons(parent)`, `button(text, fn, style, tip)`, `action(text, cmd, style, on_ok, tip)`, `note(parent, text, wariant)`,
`changed(klucz, podpis) -> bool` (prawda, gdy „podpis” się zmienił – wtedy przebuduj część), `rebuild()` (całe okno od nowa).

**Szybkie odświeżanie** (używaj zamiast „wyczyść i zbuduj”; `refresh()` chodzi 4 razy na sekundę):
- `part(klucz, box, podpis, render)` – `render` rusza tylko, gdy zmienił się podpis i gdy `box` widać (ukryta zakładka poczeka na otwarcie).
- `row_list(klucz, box, [[id, podpis, func() -> Control], …])` – lista wierszy: zmienione budują się od nowa, reszta zostaje. W `box` tylko te wiersze.
- tabela (`widgets/table.gd`): `set_rows(rows, cell, sig)` – `sig(wiersz)` zwraca to, od czego zależy wygląd wiersza; `opts.key` = pole z id.
- `later(klucz, praca)` – wykona się teraz albo w następnych klatkach, gdy ta jest już pełna (ok. 7 ms).
- Podpis musi zawierać WSZYSTKO, co widać w danym kawałku (także gotówkę, jeśli od niej zależy przycisk), ale nie liczby rosnące co minutę.
  Pilnuje tego `ui_fuzz.gd -- same=1` (okno odświeżone = okno otwarte od nowa; też w CI).

Styl przycisku: `"" | "primary" | "danger" | "ghost" | "soft"` + rozmiar `"small" | "tiny" | "big"`, np. `"primary small"`.

### Nazwy okien (rejestr – używane przez HUD, kliknięcia w świat i zdarzenia)
Gotowe: `menu`, `newgame {first, mode, scenario}`, `debug` (F9), `problems`, `message {title, text, button, on_ok, icon}`,
`confirm {title, text, on_yes, yes, no, back}`, `levelup {e}`, `event {e}`, `bankrupt`.

Do zrobienia (nazwa pliku i argumenty, których już używa reszta interfejsu):
`coop {id}`, `shop`, `market`, `board`, `plot {id}`, `collector`, `helper`, `field {plotId, bedId}`, `garden {bedId}`,
`building {id}`, `beast {id}`, `rabbits {id, animalId}`, `orchard {treeId}`, `feature {id}`, `town`, `farm {tab}`, `hen {id}`,
`stats {tab}`, `orders {id}`, `skills`, `development {branch}`, `build`, `book {tab}`, `apiary {hiveId, buildingId}`, `stand`,
`holding`, `scenario`, `scenario_intro {on_done}`, `scenario_end {newBest, nextId}`.
Etap 6: `region {village}` (mapa okolicy `ui/widgets/region_map.gd`, zaufanie, propozycja i umowa, pakowanie, zakupy, stały kurs; umowy są też w „Na dziś”), `story` (zeszyt dziadka),
`story_talk` (rozmowa – otwieraj przez `ui.events.open_story()`, które samo wybiera rozmowę albo zeszyt). HUD: 🗺️ (N), 📓 (Z).
Etap 6.3: `bank` (konto, kredyt, wpłaty na cel; HUD 🏦, klawisz X, przycisk w oknie `town`; przycisk świeci na zielono, gdy trwa kredyt). Najbliższa rata jest w „Na dziś”.
Etap 7.1: `workshop {id?}` (stanowiska, przepisy, zapas, automatyka, rozbudowa; HUD 🍲, gdy gracz ma warsztat – świeci, gdy coś gotowe), zakładka `build {tab: "workshops"}`. Wyroby mają jeden wspólny licznik 🏺 w „Dobytku”.

Etap 7.2: `agromax` (bez argumentów; HUD 🏬, gdy AGROMAX działa – świeci, gdy jedzie autobus): gazetka i autobus, karty czterech wsi z degustacją i plakatami, festyn, „Krysia pilnuje”.

Etap 7.3: `league` (`{tab: "table" | "roads"}`; HUD 🏆, klawisz V): tabela plebiscytu, punkty z podpowiedziami, drogi do potęgi; `manager` (HUD 🗝️): kandydaci,
obowiązki, granice, raport; `league_review` (`{e}` – zdarzenie `leagueReview`/`leagueYear`) i `glory_won` (`{road, all}`) – wyniki, otwierane z kolejki.
(Zagroda świnki = `building {id}` – jak `barn.js` w JS.)

## UIRoot – API dla okien i widoku
`UIRoot.instance` (albo `ui` w oknie):
- okna: `open_panel(name, args) -> UIPanel`, `toggle_panel(name, args)`, `has_panel(name)`, `enqueue_panel(name, args, key, is_valid)`
  (do kolejki – pokaże się po zamknięciu bieżącego), `message(tytuł, tekst, przycisk, on_ok, queue)`, `confirm(tytuł, tekst, on_yes, tak, nie, wstecz)`,
  `windows` (`UIWindows`: `current`, `queue`, `blocking`, `is_open(kind)`, `close()`, `refresh(force)`, `reset_layout()`);
- akcje: `dispatch(cmd) -> {ok, events|error}` (toast błędu sam), `toast(tekst, "info|good|warn|error", ms, quiet)`, `do_round()` (obchód 🚶),
  `start_skip(kind)` (⏭), `attention(powód)` (zwalnia do ×1 / przerywa przewijanie);
- świat: `view` (`GameView3D`), `screen_pos(id) -> {pos, visible}` (px interfejsu), `resolve_anchor(a)`, `focus_home()`, `on_world_click(info)`,
  `show_press_tip(info, pos)`;
- warstwy: `hud` (`bump("eggs"|"cash"|…)`, `anchor("eggs")` – cel lotu jajek/monet, `bottom()`, `close_popups()`), `toasts` (`history`, `unread`),
  `tooltip` (`show_tip(bb, pos)`, `hide_tip()`), `fx` (`fly("egg"|"coin", od, do, ile, on_each, on_done)`, `float_text`, `speech`, `confetti`),
  `attention_layer` (`groups()`, `count()`, `set_filter(on)`, `act(placeId)`), `tutorial`, `events` (`GameEvents`: `open_branch(kind)`,
  `open_rabbits(opts)`, `open_pig_pen()`, `open_collector()`, `pending_events()`, `open_pending_event()`);
- `hold` – jajka/gotówka „w locie” (HUD pokazuje wartość pomniejszoną, aż moneta doleci);
- gra: `start_new_game(opts)`, `open_new_game(opts)`, `save_game(notify)`, `load_game()`, `switch_slot("main"|"sandbox")`, `save_info(slot)`,
  `export_save()`, `import_save()`, `restart_tutorial()`, `mode()`, `open_scenario_intro/open_scenario/open_scenario_end`, `on_scenario_ended(e)`;
- ustawienia: `touch`, `density` (`set_density("dense"|"normal")`), `ui_scale` (`set_ui_scale`), `quality` (`set_quality`), `toggle_fullscreen()`,
  `build_mode` (tryb budowy: ukrywa ikony uwagi i wstrzymuje kolejkę okien), `debug`;
- błędy: `report_error(rodzaj, tekst)` → zapis gry, toast „Coś poszło nie tak – zapisano grę”, dziennik (`Game.problems`), sprzątanie okien.

Reakcja na zdarzenia gry (`Game.sim_event`) → `GameEvents.handle(e)`: przerwanie przewijania i zwolnienie do ×1 dla ważnych zdarzeń
(`IMPORTANT` jak w `main.js`), okna w kolejce (awans, zdarzenie losowe, bankructwo, koniec scenariusza), toasty, efekty (lot jajek, monety, dymki),
samouczek, zdarzenia gałęzi (`branchEvent`). Kliknięcie w świat (`view.picked`) → `GameEvents.world_click(info)` – okno obiektu.

## UIKit – klocki
`label(text, wariant)`, `para`, `rich(bbcode)`, `note(parent, text, "Note|NoteGood|NoteWarn")`, `set_text`, `set_visible`, `clear(node)`,
`section(parent, nagłówek)`, `row`, `buttons(parent, center)`, `kv`, `spacer`, `hsep`, `columns(parent, min_width)` (kolumny jak CSS grid),
`boxed(parent, "Inset|Paper")`, `chip(text, "Chip|ChipGood|ChipGold")`, `button`, `action`, `set_enabled(btn, on, dlaczego_nie)`,
`lock_note(hint)`, `qty_button(text, max, on_go)` + `qty_update`, `meter(wartość 0–1, "MeterGreen|MeterBlue|MeterLow")`, `set_meter`, `labeled_meter`,
`tabs(lista, on_change, initial)`, `chart(opts)` (wykres liniowy), `sparkline(values)`, `price_chart(history, today, forecast)`,
`sortable(on_move)` (przeciąganie za ☰ myszą i palcem + strzałki), `table(columns, opts)` (sortowanie, przyklejona 1. kolumna), `move_item`,
`zl(kwota)`, `item_line(item, qty)`. Widżety `card.gd` (`add_line`, `set_selected`) i `badge.gd` – przez `preload`.

## UITexts
`ERRORS` (kod błędu → tekst; test pilnuje, że każdy kod z `godot/sim` ma tekst), `error_text(kod)`, `zl(v)` („12 345,68 zł” z twardą spacją jak `pl-PL`),
`plural(n, jeden, kilka, wiele)`, `bb(text)` (ucieczka BBCode), nazwy towarów i ikony, `animal_status(a, data, coop, minute) -> {text, cls}`.

## Motyw – warianty typu (`theme_type_variation`)
Przyciski: `BtnPrimary`, `BtnPrimaryBig`, `BtnSmall`, `BtnDangerSmall` (+ złożenia z `UIKit.btn_variation`), `HudButton`, `HudButtonActive|Alert|Dim|Glow`,
`SpeedButton`, `SpeedButtonActive`, `CamButton`, `WinClose`, `Tab`, `TabActive`, `Card`, `CardSelected`.
Panele: `WindowFrame`, `Paper`, `Inset`, `Sticky`, `HudBar`, `HudPill`, `HudPillBump`, `HudChip`, `HudChipSandbox`, `HudChipUrgent`, `SideCard`, `BellPanel`,
`Toast`, `ToastGood|Warn|Error`, `TipPanel`, `TooltipPanel`, `TutorialBubble`, `AttnBubble`, `Chip`, `ChipGood`, `ChipGold`, `Badge`, `BadgeGreen`, `Menu`.
Napisy: `Title`, `Heading`, `Bold`, `Small`, `Tiny`, `Note`, `NoteGood`, `NoteWarn`, `Gossip`, `HudValue`, `HudUnit`, `HudIcon`, `TooltipLabel`, `TableHead`.
Wiersze tabeli `TableRow`, `TableRowAlt`; pole kodu wsi `CodeInput`; paski `MeterGreen`, `MeterBlue`, `MeterLow`.

Napis w wąskim kafelku: `UIKit.para` ma najmniejszą szerokość 90 px – w kafelku węższym niż ok. 110 px ustaw `custom_minimum_size.x = 0`.
`columns` nie robi kolumn węższych niż ich treść. `tests/tools/ui_fuzz.gd` szuka napisów wystających poza kafelek, przycisk, ramkę i brzeg okna.
Dymek nad światem (`tooltip.show_tip(tekst, punkt, follow)`) z `follow = true` jedzie za kursorem w każdej klatce; treść odświeża się co 0,2 s.

Okna nie da się zwęzić poniżej szerokości treści (`WindowFrame.content_width`), więc napisy się nie ucinają.

## Klawisze (jak w przeglądarce; każdy ma też przycisk w HUD)
Spacja – pauza, 1–4 – ×1/×2/×4/×8, I 📊, K ⭐, R 🌳, B 🔨, P 🌾, G 🏡, M 🏘️, O 📜, Esc – zamknij okno (bez okna: menu), F9 – panel testowy (tylko w wersji debug: edytor / `--debug`).

## Gra i zapis
`main.gd`: najpierw wczytuje zapis (ostatni slot z `user://ui.json`, potem drugi), dopiero potem tworzy interfejs.
Brak zapisu → okno `newgame {first: true}` (modalne). Autozapis co minutę realnie (`Game.AUTOSAVE_EVERY_S`), przy zamknięciu, pauzie aplikacji (telefon) i utracie fokusu.
Ustawienia okien interfejsu (`ui` w zapisie) podaje `Game.ui_save_provider`.

## Testy i zrzuty ekranu
- `node scripts/godot.js --script res://tests/run_tests.gd -- ui` – testy interfejsu (`godot/tests/ui/test_*.gd`; teksty błędów, `zl`, kolejka okien,
  blokada w trybie budowy, każde okno z `ui/panels` tworzy się jako `UIPanel`). `npm run godot:test` uruchamia je razem z resztą.
- `node scripts/godot.js --script res://tests/compile_all.gd` – kompilacja wszystkich skryptów.
- Zrzuty (z folderu `godot/`):
  ```
  xvfb-run -a -s "-screen 0 1440x1440x24" godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 1280x800 \
    --script res://tests/ui/ui_shot.gd -- out=/tmp/ui shots=hud,menu,newgame,levelup sizes=1280x800,1024x1366,412x915
  ```
  Parametry: `shots` – `hud`, `first`, `queue`, `bell`, `skip`, `attn` albo nazwa okna; `touch=1`, `toast=1`, `big=1`, `branches=1`,
  `run=40` (40 s gry na ×8 przed zrzutem – sprawdza reakcje na zdarzenia), `frames=12`, `quality=fast`.

## Czego jeszcze brak (następna fala)
- Okna gry z listy „do zrobienia” (kurnik, sklep, targ, pole, obora, handel, statystyki, budowa, pomocnicy…) i okna scenariusza.
- Podpowiedź trybu budowy (Obróć / Postaw / Anuluj) – na razie tylko flaga `build_mode`.
- Animacje prześwietlania jajek i miotły z `feedback.js`.

## Dymki „czego brakuje” i „?”

Wszystkie podpowiedzi przycisków rysuje `UIRoot` we własnej ramce (`ui/tooltip.gd`), a podpowiedzi Godota są wyłączone
(`project.godot → gui/timers/tooltip_delay_sec`). Dzięki temu tekst się zawija, dymek płynnie jedzie za kursorem i działa na tablecie:

- mysz: najechanie (wyszarzony przycisk i „?” po ok. 0,1 s, reszta po 0,4 s);
- palec: stuknięcie w wyszarzony przycisk albo „?”, a przytrzymanie dowolnego przycisku pokazuje jego opis i go nie naciska.

**Przycisk z powodami** – zamiast `b.disabled = …`:

```gdscript
const Why := preload("res://ui/why.gd")
UIKit.gate(b, [Why.unlock(data, farm, "rabbitPen"), Why.cash(farm, price), Why.when(full, "Klatki są pełne.")], "zwykły opis")
```

Przycisk działa, gdy lista jest pusta (`""` = nie przeszkadza). `Why.cash` i `Why.unlock` liczą tekst dopiero przy pokazaniu dymka,
więc kwoty są zawsze aktualne, także w częściach okna budowanych przez `part`. `Why.unlock` wymienia brakujące szczeble Rozwoju po kolei,
sumę punktów i złotówek, warunki oraz ile PD zostało do następnego poziomu (albo potrzebny poziom gospodarza).
Kłódka w treści okna: `UIKit.lock_for(data, funkcja)` – ten sam dymek, a stuknięcie otwiera Rozwój na właściwej gałęzi.

**Wyjaśnienie „?”** – teksty w `ui/help_texts.gd` (2–4 krótkie zdania, bez liczb z balansu, formy neutralne). Hasłem jest nazwa okna
(`UIPanel.help_key()`), w oknach budynków rodzaj budynku. „?” w nagłówku pojawia się samo; w treści: `UIKit.titled("Ul", "hive")`
albo `UIKit.help_dot("hive")`, a w kartach `row_card(…, help)`. Okna bez wyjaśnienia wpisz na listę `WITHOUT`.

Testy: `tests/ui/test_help_tips.gd`, `tests/tools/tips_e2e.gd`; zrzut z dymkiem: `tests/ui/ui_shot.gd -- shots=build tip=?`.
