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

const SAVE_SLOT := "user://zapis.json"
const AUTOSAVE_EVERY_S := 60.0
const LOG_SIZE := 200

var sim: Simulation = null
var data: Dictionary = {}
## Prędkość czasu: 0 = pauza, 1 = ×1 (dzień gry = balance.time.realSecondsPerDayAtSpeed1 sekund).
var speed := 1.0
## Ułamek minuty gry „w zapasie” (stały krok symulacji = 1 minuta gry, niezależnie od FPS).
var acc := 0.0
## Ostatnie zdarzenia (do okna dziennika): {"day", "clock", "type", "farmId", "text"}
var event_log: Array = []
var _autosave_timer := 0.0


func _ready() -> void:
	data = SimData.game_data()
	process_mode = Node.PROCESS_MODE_ALWAYS


## Nowa gra. options jak w Simulation.new_game: {"start", "difficulty", "code", "rivals", "mode", "scenario", "seed"...}.
func new_game(options: Dictionary = {}) -> void:
	var opts := options.duplicate()
	if not opts.has("seed"):
		# ziarno losujemy TU (poza symulacją) – sama symulacja nie zna zegara ani randf()
		opts["seed"] = float(randi() % 1000000000)
	if not opts.has("rivals"):
		opts["rivals"] = "classic"
	_attach(Simulation.new_game(opts, data))


func _attach(s: Simulation) -> void:
	sim = s
	acc = 0.0
	event_log.clear()
	sim.on("*", _on_sim_event)
	game_loaded.emit()


## Drobne zdarzenia (kura idzie do gniazda, PD…) – tylko dla widoku, nie do dziennika.
const QUIET := ["henToNest", "henNesting", "henLeftNest", "eggLaid", "henAte", "xpGained", "roosterCrow", "animalMoved",
	"livestockMoved", "workStarted", "workQueued", "dayStarted", "weatherChanged", "cloudy", "marketBatch", "henSad"]
## Ważne zdarzenia (jak IMPORTANT w src/main.js) – w dzienniku także dla innych gospodarstw.
const IMPORTANT := ["levelUp", "rareHatched", "henBroody", "auctionAnnounced", "goalCompleted", "farmBankrupt", "tractorBroken",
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
	speed_changed.emit(speed)


func _process(delta: float) -> void:
	if sim == null:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_EVERY_S:
		_autosave_timer = 0.0
		save_game()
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
func save_game(path: String = SAVE_SLOT) -> bool:
	if sim == null:
		return false
	var text := sim.to_save({"savedAt": Time.get_datetime_string_from_system(true) + "Z", "ui": {"speed": speed}})
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	return true


func has_save(path: String = SAVE_SLOT) -> bool:
	return FileAccess.file_exists(path)


## Wczytanie zapisu z Godota albo pliku wyeksportowanego z wersji przeglądarkowej (Menu → Eksportuj zapis).
## Zwraca "" albo opis błędu.
func load_game(path: String = SAVE_SLOT) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "Nie mogę otworzyć pliku: " + path
	return load_text(f.get_as_text())


func load_text(text: String) -> String:
	var r := Simulation.from_save(text, data)
	if r.has("error"):
		return str(r.error)
	_attach(r.sim)
	return ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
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
