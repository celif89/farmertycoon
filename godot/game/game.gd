extends Node
## Autoload „Game” – odpowiednik src/main.js (bez widoku): trzyma symulację, przyjmuje polecenia,
## odmierza czas gry, zapisuje i wczytuje gry (user://) i powiadamia widok sygnałami.
## Widok i interfejs NIGDY nie zmieniają stanu same – tylko przez Game.dispatch(command).

## Nowa gra albo wczytany zapis (widok przebudowuje się od zera).
signal game_loaded
## Zdarzenie symulacji (słownik z polem "type", zwykle też "farmId").
signal sim_event(e: Dictionary)
## Po każdej porcji minut gry (widok odświeża się co klatkę, a nie co minutę).
signal ticked
## Zmiana prędkości czasu.
signal speed_changed(speed: float)

## Przewijanie czasu („Przewiń do…”) zaczęte albo zatrzymane (reason – dlaczego zatrzymane, "" = doszło do celu).
signal skip_changed(active: bool, reason: String)
## Nowy wpis w dzienniku problemów (Menu → 🩺).
signal problem_logged(entry: Dictionary)

const WebBridge := preload("res://game/web_bridge.gd")
const SAVE_SLOT := "user://zapis.json"
## Etap 5: piaskownica ma osobny zapis (zwykła gra i scenariusz – SAVE_SLOT).
const SAVE_SANDBOX := "user://zapis-piaskownica.json"
const AUTOSAVE_EVERY_S := 60.0
const LOG_SIZE := 200
## Przewijanie: ile minut gry liczymy na klatkę (jak SKIP_STEPS_PER_FRAME w main.js).
const SKIP_STEPS_PER_FRAME := 180

var sim: Simulation = null
var data: Dictionary = {}
## Prędkość czasu: 0 = pauza, 1 = ×1 (dzień gry = balance.time.realSecondsPerDayAtSpeed1 sekund).
var speed := 1.0
## Ułamek minuty gry „w zapasie” (stały krok symulacji = 1 minuta gry, niezależnie od FPS).
var acc := 0.0
## Ostatnie zdarzenia (do okna dziennika): {"day", "clock", "type", "farmId", "text"}
var event_log: Array = []
const SaveJob := preload("res://game/save_job.gd")

var _autosave_timer := 0.0
var _save_job := {}
## Slot zapisu bieżącej gry: "main" (swobodna gra i scenariusz) albo "sandbox" (piaskownica).
var slot := "main"
## Czy gracz wybrał grę (przy pierwszym uruchomieniu interfejs tworzy grę „w tle” za ekranem nowej gry – jej nie zapisujemy).
var started := false
## Zapis z ostatniego wczytania ({version, savedAt, state, ui, migratedFrom}) – interfejs czyta z niego ui (samouczek…).
var last_save: Dictionary = {}
## Dodatkowe pola zapisu `ui` od interfejsu (krok samouczka, widziane zdarzenia): Callable() → Dictionary.
var ui_save_provider: Callable = Callable()
## Przewijanie czasu: {"kind", "target"} albo {} (patrz start_skip).
var skip: Dictionary = {}
## Ostatnia prędkość różna od pauzy (Spacja wznawia z tą prędkością).
var last_speed := 1.0
## Dziennik problemów (błędy gry, utrata grafiki…): {"at", "day", "kind", "text"}.
var problems: Array = []
var _problem_keys := {}


func _ready() -> void:
	data = SimData.game_data()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if WebBridge.active():
		_restore_stash()
		WebBridge.on_hide(_save_on_hide)


## Nowa gra. options jak w Simulation.new_game: {"start", "difficulty", "code", "rivals", "mode", "scenario", "seed"...}.
func new_game(options: Dictionary = {}) -> void:
	var opts := options.duplicate()
	if not opts.has("seed"):
		# ziarno losujemy TU (poza symulacją) – sama symulacja nie zna zegara ani randf()
		opts["seed"] = float(randi() % 1000000000)
	if not opts.has("rivals"):
		opts["rivals"] = "classic"
	last_save = {}
	var s := Simulation.new_game(opts, SimData.game_data())
	s.enable_region(opts.get("story", true) == true)
	_attach(s)
	started = true


func _attach(s: Simulation) -> void:
	sim = s
	data = s.data # scenariusze grają na danych wspólnych, zwykła gra także z warsztatami
	acc = 0.0
	event_log.clear()
	if not skip.is_empty():
		stop_skip("")
	var m: Variant = s.state.get("mode")
	slot = "sandbox" if m is Dictionary and m.get("type") == "sandbox" else "main"
	sim.on("*", _on_sim_event)
	game_loaded.emit()


## Drobne zdarzenia (kura idzie do gniazda, PD…) – tylko dla widoku, nie do dziennika.
const QUIET := ["henToNest", "henNesting", "henLeftNest", "eggLaid", "henAte", "xpGained", "roosterCrow", "animalMoved",
	"livestockMoved", "workStarted", "workQueued", "dayStarted", "weatherChanged", "cloudy", "marketBatch", "henSad"]
## Ważne zdarzenia (jak IMPORTANT w src/main.js) – w dzienniku także dla innych gospodarstw.
const IMPORTANT := ["levelUp", "rareHatched", "henBroody", "auctionAnnounced", "goalCompleted", "farmBankrupt", "tractorBroken", "storyTalk",
	"calfBorn", "pigletsBorn", "helperQuit", "weatherDamage", "cropLost", "scenarioEnded"]


func _on_sim_event(e: Dictionary, _s: Simulation) -> void:
	sim_event.emit(e)
	if QUIET.has(e.type):
		return
	var fid: Variant = e.get("farmId")
	if fid != null and fid != sim.player_id() and not IMPORTANT.has(e.type):
		return
	event_log.append({"day": sim.day(), "clock": sim.clock(), "type": e.type, "farmId": e.get("farmId"), "text": describe(e)})
	if event_log.size() > LOG_SIZE:
		event_log.pop_front()


## Jedyne wejście dla akcji gracza z interfejsu.
func dispatch(command: Dictionary) -> Dictionary:
	if sim == null:
		return {"ok": false, "error": "noGame"}
	var cmd := command.duplicate()
	if not cmd.has("farmId"):
		cmd["farmId"] = sim.player_id()
	var r := sim.dispatch(cmd)
	ticked.emit()
	return r


func set_speed(s: float) -> void:
	speed = s
	if s > 0.0 and s <= 8.0:
		last_speed = s
	if not skip.is_empty():
		stop_skip("")
	speed_changed.emit(speed)


# ---------- przewijanie czasu („Przewiń do…”, main.js → skipTarget/startSkip/stopSkip) ----------

## Minuta gry, do której przewijamy: "morning" (6:00), "market" (najbliższy targ), "hatch" (koniec wylęgu); null – nie ma do czego.
func skip_target(kind: String) -> Variant:
	if sim == null:
		return null
	var st: Dictionary = sim.state
	var mpd: float = data.balance.time.minutesPerDay
	var now: float = st.time.minute
	if kind == "morning":
		var day := floorf(now / mpd) + 1.0
		var t := GameTime.day_start_minute(day, data) + 6.0 * 60.0
		if t <= now:
			t += mpd
		return t
	if kind == "market":
		if Market.is_market_open(st):
			return null
		var md: Variant = Market.next_market_day(st, data)
		return (GameTime.day_start_minute(md, data) + 6.0 * 60.0) if md != null and J.truthy(md) else null
	if kind == "hatch":
		var times: Array = []
		var p: Dictionary = sim.player()
		for a in p.animals:
			var b: Variant = a.get("brood")
			if b is Dictionary and b.get("eggs", []).size() > 0:
				times.append(float(b.hatchAt))
		var inc: Variant = p.get("incubator")
		if inc is Dictionary and inc.get("eggs", []).size() > 0:
			times.append(float(inc.hatchAt))
		return (J.max_of(times) + 1.0) if times.size() > 0 else null
	return null


## Zaczyna przewijanie. Zwraca "" albo powód, dlaczego się nie da (tekst dla gracza).
func start_skip(kind: String) -> String:
	var target: Variant = skip_target(kind)
	if target == null:
		return {"market": "Targ jest właśnie otwarty!", "hatch": "Teraz nic się nie wykluwa – najpierw podłóż jajka pod kwokę albo do inkubatora."}.get(kind, "Nie ma do czego przewijać.")
	skip = {"kind": kind, "target": float(target)}
	skip_changed.emit(true, "")
	return ""


## Zatrzymuje przewijanie (reason – dlaczego, np. „nowy poziom!”). Gra wraca do ×1.
func stop_skip(reason: String = "") -> void:
	if skip.is_empty():
		return
	skip = {}
	speed = 1.0
	last_speed = 1.0
	speed_changed.emit(speed)
	skip_changed.emit(false, reason)


func _process(delta: float) -> void:
	if sim == null:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_EVERY_S:
		_autosave_timer = 0.0
		_start_autosave()
	_step_autosave()
	if not skip.is_empty():
		# przewijanie: dużo minut na klatkę, aż do celu albo ważnego zdarzenia (stop_skip z interfejsu)
		acc = 0.0
		var n := 0
		while not skip.is_empty() and n < SKIP_STEPS_PER_FRAME:
			if float(sim.state.time.minute) >= float(skip.target):
				stop_skip("")
				break
			sim.step()
			n += 1
		if n > 0:
			ticked.emit()
		return
	if speed <= 0.0:
		return
	var t: Dictionary = data.balance.time
	var minutes_per_second: float = t.minutesPerDay / t.realSecondsPerDayAtSpeed1
	acc += delta * minutes_per_second * speed
	# bez „lawiny” po zacięciu: najwyżej 2 dni gry naraz
	var steps := mini(int(acc), int(t.minutesPerDay) * 2)
	acc -= steps
	if acc > t.minutesPerDay:
		acc = 0.0
	for i in steps:
		sim.step()
	if steps > 0:
		ticked.emit()


# ---------- zapis ----------

## Zapis gry (ten sam format co w przeglądarce: {version, savedAt, state, ui}).
## path "" = plik bieżącego slotu (slot_path(slot)). Gry „w tle” (przed wyborem na ekranie nowej gry) nie zapisujemy.
func save_game(path: String = "") -> bool:
	_save_job = {} # pełny zapis zastępuje rozpoczęty autozapis
	var text := save_text()
	if text == "":
		return false
	return _write(path if path != "" else slot_path(slot), text)


func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	return true


## Treść zapisu bieżącej gry ("" – nie ma czego zapisywać).
func save_text() -> String:
	if sim == null or not started:
		return ""
	return sim.to_save(_save_extra())


func _save_extra() -> Dictionary:
	var ui := {"speed": speed}
	if ui_save_provider.is_valid():
		var extra: Variant = ui_save_provider.call()
		if extra is Dictionary:
			ui.merge(extra, true)
	return {"savedAt": Time.get_datetime_string_from_system(true) + "Z", "ui": ui}


## Autozapis: kopia stanu od razu, tekst po kawałku w następnych klatkach (bez szarpnięcia co minutę).
func _start_autosave() -> void:
	if sim == null or not started:
		return
	_save_job = {"job": SaveJob.new(SaveGame.save_data(sim.state, _save_extra()).duplicate(true)), "sim": sim, "slot": slot}


func _step_autosave() -> void:
	if _save_job.is_empty() or not _save_job.job.step():
		return
	var j := _save_job
	_save_job = {}
	# w międzyczasie zaczęto inną grę – tego zapisu już nie potrzeba
	if is_same(j.sim, sim) and started and j.slot == slot:
		_write(slot_path(slot), j.job.text())


# ---------- przeglądarka: zapis przy zamykaniu karty ----------

func _save_on_hide() -> void:
	var text := save_text()
	if text != "":
		_write(slot_path(slot), text)
		WebBridge.stash_save(slot, text)


## Kopia z zamykania karty wraca do pliku slotu przy starcie gry – o ile plik nie jest nowszy (gracz wrócił do karty i grał dalej).
func _restore_stash() -> void:
	for s in ["main", "sandbox"]:
		var text := WebBridge.take_stash(s)
		if text != "" and saved_at(text) >= saved_at(FileAccess.get_file_as_string(slot_path(s)) if has_save(slot_path(s)) else ""):
			_write(slot_path(s), text)


## Kiedy powstał zapis (napis „2026-01-31T12:00:00Z” – da się porównywać); "" – to nie zapis.
static func saved_at(text: String) -> String:
	var v: Variant = JSON.parse_string(text) if text != "" else null
	return str(v.get("savedAt", "")) if v is Dictionary else ""


## Ścieżka pliku zapisu slotu: "main" | "sandbox".
func slot_path(s: String) -> String:
	return SAVE_SANDBOX if s == "sandbox" else SAVE_SLOT


func has_save(path: String = SAVE_SLOT) -> bool:
	return FileAccess.file_exists(path)


## Usuwa zapis slotu (nowa gra w tym slocie).
func clear_save(s: String) -> void:
	_save_job = {}
	if FileAccess.file_exists(slot_path(s)):
		DirAccess.remove_absolute(slot_path(s))


## Krótki opis gry do menu i zapisu: tryb, start, kod wsi, dzień.
func game_info() -> Dictionary:
	if sim == null:
		return {}
	var st: Dictionary = sim.state
	var m: Variant = st.get("mode")
	var dev: Variant = sim.player().get("development")
	var scen: Variant = st.get("scenario")
	var world: Variant = st.get("world")
	return {"mode": m.get("type", "free") if m is Dictionary else "free", "start": dev.get("start") if dev is Dictionary else null,
		"scenario": scen.get("id") if scen is Dictionary else null, "code": world.get("code") if world is Dictionary else null, "day": sim.day()}


## Dziennik problemów (Menu → 🩺): ten sam problem zapisujemy raz na sesję.
func log_problem(kind: String, text: String) -> void:
	var key := kind + "|" + text.left(200)
	if _problem_keys.has(key):
		return
	_problem_keys[key] = true
	var e := {"at": Time.get_datetime_string_from_system(false, true), "day": sim.day() if sim != null else null, "kind": kind, "text": text.left(400)}
	problems.append(e)
	if problems.size() > 100:
		problems.pop_front()
	problem_logged.emit(e)


## Wczytanie zapisu z Godota albo pliku wyeksportowanego z wersji przeglądarkowej (Menu → Eksportuj zapis).
## Zwraca "" albo opis błędu.
func load_game(path: String = "") -> String:
	if path == "":
		path = slot_path(slot)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "Nie mogę otworzyć pliku: " + path
	return load_text(f.get_as_text())


func load_text(text: String) -> String:
	var r := Simulation.from_save(text, SimData.full_data()) # zapis może mieć warsztaty – dane dopasuje enable_region
	if r.has("error"):
		return str(r.error)
	last_save = r.save if r.save is Dictionary else {}
	r.sim.enable_region() # etap 6.1: starsze zapisy też dostają sąsiednie wsie i zeszyt dziadka
	_attach(r.sim)
	started = true
	return ""


func _notification(what: int) -> void:
	# zapis przy zamknięciu, zejściu aplikacji w tło (telefon, tablet) i utracie fokusu okna
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()


# ---------- teksty ----------

## Polskie nazwy częstych zdarzeń (pełne teksty okien – etap 6b).
const EVENT_NAMES := {
	"eggsCollected": "zebrano jajka", "sold": "sprzedaż", "bought": "zakup", "levelUp": "nowy poziom",
	"henBought": "kupiono kurę", "goalCompleted": "cel osiągnięty", "orderNew": "nowe zamówienie", "orderDone": "zamówienie wykonane",
	"orderFailed": "zamówienie nieudane", "marketOpened": "targ otwarty", "marketClosed": "targ zamknięty", "waterEmpty": "brak wody",
	"fieldWorkDone": "praca w polu skończona", "cropReady": "plon gotowy", "cropLost": "plon stracony", "weatherDamage": "szkody po pogodzie",
	"tractorBroken": "ciągnik zepsuty", "milkCollected": "zlewnia odebrała mleko", "calfBorn": "urodziło się cielę",
	"pigletsBorn": "urodziły się prosięta", "kitsBorn": "urodziły się króliczki", "buildingBuilt": "nowy budynek",
	"livestockBought": "kupiono zwierzę", "helperHired": "zatrudniono pomocnika", "helperReport": "raport pomocnika",
	"auctionAnnounced": "licytacja działki", "farmBankrupt": "bankructwo", "rareHatched": "rzadkie pisklę",
	"honeyHarvested": "miodobranie", "swarm": "rójka!", "fruitRipe": "owoce dojrzały", "scrapsReady": "resztki od sąsiada",
	"rungBought": "nowy szczebel rozwoju", "skupSell": "sprzedaż w skupie", "farmRoundDone": "obchód gospodarstwa",
	"henBroody": "kura chce wysiadywać", "chickGrown": "pisklę dorosło", "broodHatched": "wykluły się pisklęta",
	"scenarioEnded": "koniec scenariusza", "debtInstallment": "rata długu",
}


## Krótki opis zdarzenia do dziennika (pełne teksty okien – etap 6b).
func describe(e: Dictionary) -> String:
	for k in ["text", "message", "title", "name"]:
		if e.get(k) is String and e[k] != "":
			return e[k]
	var farm_name := ""
	if e.get("farmId") != null:
		var f: Variant = sim.farm(e.farmId)
		if f != null:
			farm_name = f.name
	var what: String = EVENT_NAMES.get(e.type, e.type)
	return ("%s: %s" % [farm_name, what]) if farm_name != "" else what
