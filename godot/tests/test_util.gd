class_name TestUtil
extends TestCase
## Wspólne pomocnicze funkcje testów – odpowiednik tests/helpers.js.
## Dziedziczy po TestCase tylko dlatego, że runner wczytuje każdy plik test_*.gd (tu nie ma funkcji test_*).

const P := "farm1"


## Minut w dniu gry.
static func day() -> int:
	return int(SimData.game_data().balance.time.minutesPerDay)


## Nowa gra z wyłączonymi zdarzeniami losowymi (chyba że events = true).
## patch: Callable(data) – zmiana danych przed startem (dane są kopią).
static func new_sim(opts: Dictionary = {}) -> Simulation:
	var data := SimData.clone_data()
	var events: bool = opts.get("events", false)
	if not events:
		for d in data.events.defs.values():
			d["chance"] = 0.0
	var patch: Variant = opts.get("patch")
	if patch != null:
		patch.call(data)
	var sim := Simulation.new_game({"seed": opts.get("seed", 1.0), "difficulty": opts.get("difficulty", "normal")}, data)
	if not events:
		sim.state.settings.difficulty.params["eventFrequency"] = 0.0
	return sim


## Utrzymuje kurniki w porządku (woda i czystość), żeby nie zaburzały testów nieśności.
static func keep_tidy(sim: Simulation) -> void:
	sim.on("dayStarted", func(_e, s: Simulation) -> void:
		for f in s.state.farms:
			for c in f.coops:
				c["water"] = 1.0
				c["dirt"] = 0.0
	)


static func player(sim: Simulation) -> Dictionary:
	return sim.farm(P)


## Przewija czas do konkretnej godziny (dziś albo jutro).
static func advance_to(sim: Simulation, hour: float) -> void:
	var target := J.round(hour * 60.0)
	var d := float(day())
	sim.step()
	while fmod(sim.state.time.minute, d) != target:
		sim.step()


## Ustawia poziom gospodarstwa razem ze szczeblami drzewka rozwoju ze starej drabiny.
static func set_level(farm: Dictionary, level: float) -> void:
	Progression.set_legacy_level(SimData.game_data(), farm, level)


## Liczba elementów spełniających warunek.
static func count(arr: Array, pred: Callable) -> int:
	var n := 0
	for x in arr:
		if pred.call(x):
			n += 1
	return n
