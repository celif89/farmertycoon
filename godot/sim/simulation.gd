class_name Simulation
extends RefCounted
## Główny obiekt symulacji – odpowiednik src/sim/simulation.js. Czysta logika – bez węzłów i bez rysowania.
##
##   var sim := Simulation.new_game({"difficulty": "normal"})
##   sim.on("eggLaid", func(e, s): ...)
##   sim.dispatch({"type": "collectEggs", "farmId": sim.player_id(), "coopId": "coop2"})
##   sim.advance(60) # 60 minut gry
##
## Boty (gospodarstwa „ai”) co minutę sprawdzają, czy to pora ich decyzji, i wysyłają
## polecenia przez ten sam dispatch co gracz.

const Bank := preload("res://sim/bank.gd")
const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")
const Processing := preload("res://sim/processing.gd")
const Manager := preload("res://sim/manager.gd")

var state: Dictionary
var data: Dictionary
## Sterowanie gospodarstwem gracza przez bota (raport balansu, test zgodności): {"farmId", "profile"} albo null.
var autopilot: Variant = null
## typ zdarzenia (albo "*") → tablica Callable(e, sim)
var listeners: Dictionary = {}
## Słuchacz zdarzeń nie może zepsuć minuty gry. W GDScript nie ma wyjątków – błąd w słuchaczu przerywa tylko
## jego wywołanie, więc ta zmienna służy jedynie zgodności z wersją JS (Game ustawia tu swój dziennik).
var on_listener_error: Variant = null
## Wywoływane po każdym dispatch: Callable(cmd, result) – test zgodności zapisuje tu listę poleceń.
var on_dispatch: Variant = null


func _init(p_state: Dictionary, p_data: Dictionary = {}, opts: Dictionary = {}) -> void:
	state = p_state
	data = p_data if not p_data.is_empty() else SimData.game_data()
	autopilot = opts.get("autopilot")


static func new_game(options: Dictionary = {}, p_data: Dictionary = {}, sim_options: Dictionary = {}) -> Simulation:
	var d := p_data if not p_data.is_empty() else SimData.game_data()
	return Simulation.new(SimState.create_new_game(d, options), d, sim_options)


## Wczytanie zapisu. Zwraca {"sim": Simulation, "save": {...}} albo {"error": "opis"}.
static func from_save(text: Variant, p_data: Dictionary = {}) -> Dictionary:
	var d := p_data if not p_data.is_empty() else SimData.game_data()
	var save: Variant = SaveGame.deserialize_save(text, d)
	if save == null or (save is Dictionary and save.has("error")):
		return {"error": save.error if save is Dictionary else "Nie udało się wczytać zapisu."}
	return {"sim": Simulation.new(save.state, d), "save": save}


## Etap 6.1 (tylko Godot): włącza region (sąsiednie wsie) i fabułę – w nowej grze i we wczytanym zapisie. Nie dotyczy
## scenariuszy (mają własne cele i termin). story = false: nowa gra bez fabuły (można ją włączyć później w zeszycie).
## Testy zgodności z wersją JS tego nie wołają, więc przebieg gry wzorcowej się nie zmienia.
func enable_region(story: bool = true) -> void:
	var m: Variant = state.get("mode")
	var kind: String = str(m.get("type", "free")) if m is Dictionary else "free"
	if kind == "scenario":
		if is_same(data, SimData.full_data()):
			data = SimData.game_data()
		return
	# etap 7.1: warsztaty i wyroby dokładają się do danych (własne dane z testów – na miejscu)
	if is_same(data, SimData.game_data()):
		data = SimData.full_data()
	elif not data.items.has("bread"):
		data = SimData.extend(data)
	Region.ensure(state, data)
	Bank.ensure(player())
	Processing.ensure(state, data, player())
	if kind != "sandbox":
		Story.ensure(state, data, story)


func to_save(extra: Variant = null) -> String:
	return SaveGame.serialize_save(state, extra)


func player_id() -> String:
	return SimState.player_farm(state).id


func player() -> Dictionary:
	return SimState.player_farm(state)


func farm(id: String) -> Variant:
	return SimState.find_farm(state, id)


# ---- zdarzenia ----
func on(type: String, fn: Callable) -> Callable:
	if not listeners.has(type):
		listeners[type] = []
	listeners[type].append(fn)
	return func() -> void: listeners[type].erase(fn)


func emit(events: Array) -> void:
	for e in events:
		for fn in listeners.get(e.type, []).duplicate():
			fn.call(e, self)
		for fn in listeners.get("*", []).duplicate():
			fn.call(e, self)


# ---- polecenia ----
## Jedyne wejście dla akcji gracza, botów i (w przyszłości) sieci.
func dispatch(command: Dictionary) -> Dictionary:
	var result: Dictionary = Commands.apply_command(state, data, command)
	if result.ok:
		result.events = result.events + Goals.update_goals(state, data)
		emit(result.events)
	if on_dispatch != null:
		on_dispatch.call(command, result)
	return result


## Czy gospodarstwem steruje bot (ai albo autopilot gracza).
func bot_profile(f: Dictionary) -> Variant:
	if f.ownerType == "ai":
		return AiController.profile_of(data, f)
	if autopilot != null and autopilot.farmId == f.id:
		return AiController.profile_of(data, f, autopilot.profile)
	return null


func run_bots() -> void:
	var mod := GameTime.minute_of_day(state.time.minute, data)
	var exec := func(cmd: Dictionary) -> Dictionary: return dispatch(cmd)
	for f in state.farms:
		if J.truthy(f.get("bankrupt")):
			continue
		var profile: Variant = bot_profile(f)
		if profile == null:
			continue
		for phase in AiController.ai_phases_at(state, data, f, mod, profile):
			var override: Variant = null if f.ownerType == "ai" else autopilot.profile
			AiController.run_ai_phase(state, data, f, phase, exec, override)


## Pomocnicy ze wsi robią obchód o ustalonych godzinach – przez zwykły dispatch.
func run_helpers() -> void:
	var mod := GameTime.minute_of_day(state.time.minute, data)
	var hit := false
	for h in data.balance.helper.rounds:
		if J.round(h * 60.0) == mod:
			hit = true
			break
	if not hit:
		return
	for f in state.farms:
		if J.truthy(f.get("bankrupt")) or f.get("helpers") == null or f.helpers.size() == 0:
			continue
		for cmd in Helpers.helper_round(state, data, f):
			dispatch(cmd)


## Dojarka: sama doi krowy na początku każdego dojenia (też przez dispatch).
func run_machines() -> void:
	var mod := GameTime.minute_of_day(state.time.minute, data)
	for f in state.farms:
		if J.truthy(f.get("bankrupt")):
			continue
		for cmd in Helpers.machine_round(state, data, f, mod):
			dispatch(cmd)
		for cmd in Automation.device_commands(state, data, f, mod, Helpers.feed_plan): # etap 5.1: urządzenia
			dispatch(cmd)


## Zarządca (etap 7.3): te same polecenia co gracz, przez dispatch. Wynik trafia do raportu dnia.
func run_manager() -> void:
	if not state.get("region") is Dictionary:
		return
	var mod := GameTime.minute_of_day(state.time.minute, data)
	for f in state.farms:
		if J.truthy(f.get("bankrupt")):
			continue
		for cmd in Manager.commands(state, data, f, mod):
			var cash: float = f.cash
			Manager.after(state, data, f, cmd, dispatch(cmd), cash)


# ---- czas ----
## Jeden stały krok = 1 minuta gry.
func step() -> Array:
	var ai_decide := func(f: Dictionary, act: Dictionary) -> Variant: return AiController.ai_event_decision(state, data, f, act)
	var events: Array = Rules.step_minute(state, data, ai_decide)
	events.append_array(Goals.update_goals(state, data))
	emit(events)
	run_helpers()
	run_machines()
	run_manager()
	run_bots()
	return events


func advance(minutes: int) -> void:
	for i in minutes:
		step()


## Panel testowy: wywołaj zdarzenie od razu.
func force_event(def_id: String, farm_id: Variant = null) -> Array:
	var events: Array = Events.force_event(state, data, def_id, farm_id)
	emit(events)
	return events


func day() -> float:
	return GameTime.day_of(state.time.minute, data)


func hour() -> float:
	return GameTime.hour_of(state.time.minute, data)


func clock() -> String:
	return GameTime.format_clock(state.time.minute, data)


func calendar() -> Dictionary:
	return GameTime.calendar_of(state.time.minute, data)
