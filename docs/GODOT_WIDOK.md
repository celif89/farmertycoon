# Widok 3D w Godocie (etap 6b) – przewodnik

Widok gry w Godocie to przeniesiony `src/view/` (Three.js). Ma wyglądać **lepiej** niż w przeglądarce: te same modele
low-poly („zabawkowa diorama”), ale z miękkimi cieniami, światłem otoczenia (SSAO na komputerze), poświatą okien nocą,
mgłą oddalenia, rozmyciem brzegów kadru (tilt-shift), wiatrem w liściach i śniegiem w shaderze.

## Zasady (jak w JS)
- Widok **tylko czyta** `Game.sim.state` i reaguje na zdarzenia. Nigdy nie zmienia stanu. Akcje gracza idą przez `Game.dispatch`.
- Własna losowość widoku: `VRand` (mulberry32). Nie wolno używać `SimRng` ani zmieniać `state.rng`.
- Modele tylko przez `Models.create("nazwa", opcje)`. Model z pliku .glb podmienia się w jednym miejscu (`Models.register`).
- Kolory z palety: `Pal.c("nazwa", i)` (to samo co `PALETTE` w `src/view/palette.js`), liczby balansu z `Game.data`.
- Komentarze po polsku, nazwy po angielsku, GDScript ze statycznym typowaniem.
- **Nowe pliki widoku nie mają `class_name`** (poza fundamentem). Warstwy i modele są wczytywane po ścieżce,
  pomocnicze skrypty – `preload("res://...")`. Dzięki temu nie trzeba odświeżać pamięci klas (`godot --import`).

## Pliki
| Plik | Co robi |
|---|---|
| `main.tscn` / `main.gd` | Główna scena: `GameView3D` („World”) + `CanvasLayer` „UI” (`res://ui/ui_root.gd`). |
| `view/world/game_view.gd` (`GameView3D`) | Spina warstwy, kamerę, dzień/noc; klikanie (`add_pick`), pozycje obiektów (`world_pos_of`, `screen_pos`), `fx()`. |
| `view/world/view_layer.gd` (`ViewLayer`) | Klasa bazowa warstwy: `setup`, `reset(state)`, `sync(state)`, `update(ctx)`, `on_event(e, state)`, `world_pos(what)`. |
| `view/world/camera_rig.gd` (`CameraRig`) | Kamera jak `cameraController.js`: mysz (lewy – przesuw, środkowy/prawy – obrót i pochylenie), kółko, Q/E, WASD, dotyk (1 palec – przesuw, 2 – szczypanie i obrót), przytrzymanie, gesty gładzika na Macu. |
| `view/world/day_night.gd` (`DayNight`) | Niebo, słońce i księżyc z cieniami, mgła, poświata, światło okien i latarni (`add_lantern`), jakość grafiki (`apply_quality`). |
| `view/world/layout.gd` (`ViewLayout`) | Mapa: działki, drogi (`road_samples`, `road_path`), staw, domy, `height_at(x, z)` (teren – co do bitu jak w JS), `ground(x, z)`. |
| `view/kit/geo.gd` (`Geo`) | Bryły płasko cieniowane (pamięć podręczna): `box`, `cyl`, `cone`, `sphere`, `ico`, `plane`, `extrude`, `from_triangles`, `flatten`. |
| `view/kit/mat.gd` (`Mat`) | Materiały (shader `toy.gdshader`): `Mat.of(kolor, opcje)`, `Mat.plain` (bez śniegu), `Mat.window_mat(i)` (okna świecą nocą). |
| `view/kit/parts.gd` (`Parts`) | Klocki modeli: `box/cyl/cone/sphere/ico/mesh(parent, …, kolor, x, y, z)`, `group`, `gable`, `gable_roof`, `sign_label`. |
| `view/kit/mesh_kit.gd` (`MeshKit`) | `merge_static(root)` – nieruchomy model w jedno wywołanie rysowania; `bake_mesh(root)` – siatka do `MultiMesh`. |
| `view/kit/palette.gd` (`Pal`), `view/kit/vrand.gd` (`VRand`) | Paleta kolorów; losowość widoku i drobne funkcje (`damp`, `angle_damp`, `smoothstep`, `hash01`). |
| `view/models/models.gd` (`Models`) | Rejestr modeli. Każdy plik z listy `MODEL_SCRIPTS` ma `static func register_all()`. |
| `view/layers/*_layer.gd` | Warstwy (lista `GameView3D.LAYER_SCRIPTS`): world, seasons, effects, plots, coops, hens, farm, branches, traffic, trips (kursy do sąsiednich wsi: `view/models/transport.gd`), villagers. |
| `game/debug_tools.gd` (`DebugTools`) | Narzędzia F9: `big_farm`, `all_branches`, `give_tractor`, `grow`, `weather`, `skip_to_season_day`, `level`. |
| `tests/tools/shot.gd` | Zrzut ekranu gry z parametrami (pora roku, godzina, rozbudowane gospodarstwo…) – opis w pliku. |

### Powierzchnie i roślinność
- **Rodzaj powierzchni siedzi w kanale alfa koloru**, wzór rysuje `toy.gdshader` z położenia bryły (bez UV, przeżywa scalanie):
  `Pal.tiles` (dachówka), `Pal.planks` (deski poziome), `Pal.boards` (pionowe), `Pal.plaster` (tynk), `Pal.brick` (cegła). Działa tylko na bryłach
  przyjmujących śnieg (`Mat.of`). `Parts.gable_roof` kryje dach dachówką sam (`"plain": true` – gładki), `Parts.box` z kolorem ściany ma cień przy ziemi (`Geo.wall`).
- Szum `assets/textures/noise.png` (`scripts/noise-texture.py`, `Mat.noise()`); materiał z własnym shaderem: `Mat.shader(SHADER, {...})`.
- Łąka `ground.gdshader`: gładka siatka, alfa wierzchołka = ile trawy. Kępki (`grass.gdshader`) biorą barwę z tej samej funkcji `meadow_tone`, więc wyrastają z ziemi.
- Drogi i wybiegi `road.gdshader`: UV.x w poprzek (±1 = brzeg rozpływa się w trawie), UV.y wzdłuż; `lanes = 0` – sama ziemia bez kolein.
- Korony drzew `Nature._crown`: obłoki z malowanym światłem (dół ciemny, góra jasna); drzewa i krzewy w kawałkach mapy (niewidoczne się nie rysują).

## Kontrakt warstwy
```gdscript
extends ViewLayer
## Kurniki (odpowiednik src/view/coopsView.js).

func setup() -> void: ...            # raz; view, data są ustawione
func reset(state: Dictionary) -> void: ...  # nowa gra / wczytanie: wyczyść (clear_children) i zbuduj od nowa
func sync(state: Dictionary) -> void: ...   # co 0,25 s i po ważnych zdarzeniach: dodaj/usuń obiekty; przebudowa tylko po zmianie „podpisu”
func update(ctx: Dictionary) -> void: ...   # co klatkę: ruch i animacje
func on_event(e: Dictionary, state: Dictionary) -> void: ...  # zdarzenie symulacji: e.type, e.farmId…
func world_pos(what: String) -> Variant: ... # Vector3 albo null: "coop3", "nest:coop3", "b12"…
```
`ctx`: `state`, `data`, `minute` (z ułamkiem – płynny ruch), `day`, `hour`, `cal`, `season` (`cal.season`), `dt` (sekundy realne),
`game_dt` (minuty gry w tej klatce; 0 w pauzie), `speed`, `daytime`, `night` (0..1), `focus` (punkt kamery), `cam_distance`, `time`, `player_id`.

Z warstwy dostępne są: `view.camera`, `view.day_night`, `view.player_id`, `view.layer("coops")` (inna warstwa),
`view.add_pick(węzeł, {"type": "coop", "id": ...}, AABB_lokalny, priorytet)` (mniejszy priorytet wygrywa; bez fizyki),
`view.fx("sparkle", [pos, 8, Color(...)])` (efekty – bezpieczne, gdy warstwy efektów brak), `view.sync_all()`.
Typy wyboru (`info.type`) jak `userData.pick` w JS: `coop`, `building`, `bed`, `meadow`, `tree`, `feature`, `scraps` (`houseId`),
`swarm`, `beast`, `hen`, `plot`, `shop`, `market`, `board`, `collector`, `town`, `stand`, `hive`…

## Przenoszenie z Three.js
- Układ współrzędnych ten sam (prawoskrętny, Y w górę), `x`, `z` z `map.json` 1:1. `rotation.y = a` – ten sam kąt.
- Kolejność obrotów: Three.js XYZ, Godot domyślnie YXZ. `Parts.*` ustawia `EULER_ORDER_XYZ`; własne `Node3D` z obrotem w kilku osiach – ustaw sam.
- Trójkąty: Godot rysuje przód zgodnie z ruchem wskazówek zegara. `Geo.from_triangles`/`extrude`/`ico` przyjmują kolejność z Three.js i same ją odwracają.
- `new THREE.Group()` → `Parts.group(parent, x, y, z)`; `mesh.scale.set` → `node.scale = Vector3(...)`; `userData.x` → `node.set_meta("x", ...)`.
- `InstancedMesh` → `MultiMeshInstance3D` (`MeshKit.bake_mesh(model)` daje siatkę); kolor sztuki – `use_colors` i `Mat.baked()`.
- Tekstura z napisem / emoji (sprites.js) → `Label3D` (`billboard = BILLBOARD_ENABLED`, `no_depth_test` dla ikon nad głową).
- Obiekty zdejmowane na dobre: `queue_free()` (Godot sam zwalnia pamięć karty; współdzielone siatki z `Geo` są w pamięci podręcznej).
- Kąty: `atan2(z, x)` widoku może być zwykłym `atan2` (losowość i ruch widoku nie muszą zgadzać się co do bitu).

## Lepiej niż w przeglądarce – co wolno
- Cienie są włączone dla wszystkich brył (`cast_shadow` domyślnie). Drobnicę (źdźbła, kamyki, cząsteczki) – bez cieni.
- `GPUParticles3D`/`CPUParticles3D` dla kurzu, deszczu, śniegu, iskier (na telefonie – `CPUParticles3D`, mało cząstek).
- Własny shader tylko, gdy `toy.gdshader` nie wystarcza (woda stawu, trawa). Zachowaj ciepłą paletę – bez czystej czerni.
- Wydajność: nieruchome rzeczy scalaj (`MeshKit.merge_static`), powtarzalne – `MultiMesh`; z daleka bez animacji (`ctx.cam_distance`).

## Jak sprawdzać
- Kompilacja: `node scripts/godot.js --script res://tests/compile_all.gd` (z katalogu repozytorium).
- Zrzut (Linux bez monitora; Vulkan programowy): z katalogu `godot/`
  `xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 1280x800 --script res://tests/tools/shot.gd -- out=/ścieżka/a.png big=1 hour=11`
  Parametry: `season=0..3 day= hour= big=1 branches=1 start=pasieka grow=0.8 weather=rain x= z= dist= rot= run=60 ui=0` (opis w pliku).
- W edytorze: otwórz `godot/project.godot`, F5.
- Test dotyku: `xvfb-run -a -s "-screen 0 800x1280x24" godot --path . --audio-driver Dummy --rendering-driver vulkan --resolution 800x1280 --script res://tests/tools/touch_e2e.gd`
  (z `godot/`; potrzebny ekran – w `--headless` okno ma 0×0). Wynik „DOTYK OK”.
- Wydajność: `shot.gd` wypisuje wywołania rysowania, trójkąty, pamięć grafiki; `godot --headless --path . --script res://tests/tools/tri_report.gd -- big=1`
  – trójkąty w podziale na części. Budżet orientacyjny na tablet: < 500 wywołań, < 1 mln trójkątów w kadrze (z cieniami).
  Programowy Vulkan (lavapipe) rysuje 1–5 klatek/s – płynności nie da się tu ocenić, tylko wygląd i liczby.

## Co wyszło przy przenoszeniu (warto pamiętać)
- `MeshKit.merge_static` nie przenosi współrzędnych UV (bryły z UV i bez nich nie mogą być w jednej siatce).
- Rejestr modeli: fabryki jako funkcje statyczne albo lambdy – rejestr czyści się przy wyjściu (`Models.clear`), bo lambdy w statycznym słowniku
  wywracały Godota przy zamykaniu.
- `quit()` wprost po `await RenderingServer.frame_post_draw` zawiesza Godota – najpierw `await process_frame`.
- Zdarzenia dotyku w teście podaje się we współrzędnych okna (`root.get_final_transform() * punkt`); stuknięcie = dotknięcie i puszczenie
  w tej samej klatce (przy 1 klatce/s czekanie klatkę zrobiłoby z tego przytrzymanie).
- Emoji: zwykła czcionka MSDF ich nie rysuje – `SystemFont` z „Noto Color Emoji” / „Apple Color Emoji” / „Segoe UI Emoji”.
