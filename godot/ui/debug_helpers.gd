extends RefCounted
## Dodatkowe narzędzia panelu testowego F9 (main.js → debug*), których nie ma w game/debug_tools.gd.
## Zmieniają stan gry poza zasadami – tylko do testów (panel F9 w wersji deweloperskiej).


const Contracts := preload("res://sim/contracts.gd")
const Agromax := preload("res://sim/agromax.gd")
static func _sync(ui: Node) -> void:
	if ui.view != null and ui.view.has_method("sync_all"):
		ui.view.call("sync_all")


static func skip(ui: Node, minutes: int) -> void:
	DebugTools.skip_time(Game, minutes)
	_sync(ui)


static func to_next_market(ui: Node) -> void:
	var mpd := int(Game.data.balance.time.minutesPerDay)
	for i in mpd * 8:
		if Game.sim.state.market.session.get("open", false):
			break
		Game.sim.step()
	_sync(ui)


static func to_season(ui: Node, idx: int) -> void:
	ui.windows.close()
	DebugTools.skip_to_season_day(Game, idx, 1, 9.0)
	_sync(ui)


static func xp(_ui: Node, n: float) -> void:
	var events := []
	Progression.add_xp_raw(Game.data, Game.sim.player(), n, "debug", events)
	Game.sim.emit(events)


static func swarm_now(ui: Node) -> void:
	var p: Dictionary = Game.sim.player()
	var events: Array = Apiary.debug_swarm(Game.sim.state, Game.data, p)
	if events.is_empty():
		ui.toast("Rój już siedzi na drzewie – złap go!" if J.truthy(p.get("swarm")) else "Nie masz uli z pszczołami.", "warn")
		return
	Game.sim.emit(events)
	ui.toast("🐝 Rójka! Rój siedzi na drzewie – złap go do pustego ula, zanim odleci.", "good", 5000)


static func kits_now(ui: Node) -> void:
	var events: Array = Rabbits.debug_kits(Game.sim.state, Game.data, Game.sim.player())
	if events.is_empty():
		ui.toast("Brak samicy królika w klatce.", "warn")
		return
	Game.sim.emit(events)
	_sync(ui)
	var n: Variant = 0
	for e in events:
		if e.type == "kitsBorn":
			n = e.get("count", 0)
	ui.toast("🐇 Króliczki! %s młodych w klatce." % J.str(n), "good", 4000)


static func scenario_end(ui: Node, result: String) -> void:
	if Game.sim.state.get("scenario") == null:
		ui.toast("To nie jest scenariusz – zacznij go z ekranu nowej gry.", "warn")
		return
	var events: Variant = Scenarios.force_scenario_end(Game.sim.state, Game.data, result)
	if not (events is Array) or (events as Array).is_empty():
		ui.toast("Scenariusz już się skończył.", "warn")
		return
	ui.windows.close()
	Game.sim.emit(events)


static func unlock_farm(ui: Node) -> void:
	DebugTools.level(Game, 10)
	var p: Dictionary = Game.sim.player()
	p["cash"] = float(p.cash) + 600.0
	ui.toast("🔓 Pole, ciągnik, obora i chlewik odblokowane (+600 zł). Wytycz pole: P, budynki: B.", "good", 5000)


static func give_tractor(ui: Node) -> void:
	DebugTools.give_tractor(Game)
	_sync(ui)
	ui.toast("🚜 Masz ciągnik z pługiem, siewnikiem, przyczepą, kosiarką i opryskiwaczem (+60 l paliwa).", "good", 4000)


static func grow(ui: Node, amount: float) -> void:
	DebugTools.grow(Game, amount)
	_sync(ui)
	ui.toast("🌾 Wszystko dojrzało – żniwa! (okno Pole → Gotowe → Zbiór)" if amount >= 1.0 else "🌱 Uprawy podrosły.", "good")


static func weather(_ui: Node, kind: String) -> void:
	var st: Dictionary = Game.sim.state
	var p: Dictionary = Game.sim.player()
	if kind == "drought":
		for b in p.beds:
			b["moisture"] = minf(float(b.moisture), 0.1)
		DebugTools.weather(Game, kind)
		Game.sim.force_event("drought", p.id)
	elif kind == "hail":
		for b in p.beds:
			if b.get("crop") != null:
				b["growth"] = maxf(float(b.growth), 0.3)
		DebugTools.weather(Game, kind)
		var e: Variant = FarmTick.weather_damage(st, Game.data, p, "hail")
		if e != null:
			Game.sim.emit([e])
	else:
		DebugTools.weather(Game, kind)


static func cow_birth(ui: Node) -> void:
	var p: Dictionary = Game.sim.player()
	var find_cow := func() -> Variant:
		for a in p.get("livestock", []):
			if a.get("role") == "cow":
				return a
		return null
	var cow: Variant = find_cow.call()
	if cow == null:
		DebugTools.level(Game, 9)
		p["cash"] = float(p.cash) + 500.0
		var shed: Variant = null
		for b in p.buildings:
			if b.type == "cowshed":
				shed = b
		if shed == null:
			var spot: Variant = Land.find_free_spot(Game.sim.state, Game.data, p, 1.0, "cowshed")
			if spot is Dictionary:
				var cmd := {"type": "build", "farmId": p.id, "kind": "cowshed"}
				cmd.merge(spot)
				Game.sim.dispatch(cmd)
			for b in p.buildings:
				if b.type == "cowshed":
					shed = b
		if shed != null:
			Game.sim.dispatch({"type": "buyLivestock", "farmId": p.id, "kind": "cow", "breed": "polishRed", "buildingId": shed.id})
		cow = find_cow.call()
	if cow == null:
		ui.toast("Nie udało się postawić obory – brak miejsca na działce.", "warn")
		return
	cow["pregnantDays"] = 1.0
	cow["sireBreed"] = cow.breed
	var mpd := int(Game.data.balance.time.minutesPerDay)
	skip(ui, mpd - int(Game.sim.state.time.minute) % mpd + 5)


static func big_farm(ui: Node) -> void:
	ui.windows.close()
	DebugTools.big_farm(Game)
	_sync(ui)
	var p: Dictionary = Game.sim.player()
	var hens := 0
	for a in p.animals:
		if a.stage == "adult" and a.sex == "hen":
			hens += 1
	ui.toast("🏭 Rozbudowane gospodarstwo: %d kur, %d zwierząt w oborze i chlewiku, %d zagonów." % [hens, p.get("livestock", []).size(), p.beds.size()], "good", 6000)


static func _free_hen() -> Variant:
	for a in Game.sim.player().animals:
		if a.sex == "hen" and a.stage == "adult" and a.get("brood") == null:
			return a
	return null


static func brood(ui: Node) -> void:
	var hen: Variant = _free_hen()
	if hen == null:
		return
	var eggs: Array = []
	for i in 5:
		eggs.append({"fertile": true})
	Animals.start_brood(Game.sim.state, Game.data, hen, eggs)
	hen.brood["hatchAt"] = float(Game.sim.state.time.minute) + 120.0
	ui.toast("%s wysiaduje 5 jajek – pisklęta za 2 godziny gry." % hen.name, "good")


static func rare_hatch(ui: Node, breed: String) -> void:
	var hen: Variant = _free_hen()
	if hen == null:
		return
	Animals.start_brood(Game.sim.state, Game.data, hen, [{"fertile": true, "breed": breed, "sire": breed, "motherId": hen.id}])
	hen.brood["hatchAt"] = float(Game.sim.state.time.minute) + 30.0
	ui.toast("%s wysiaduje jajko rasy %s – wylęg za pół godziny gry." % [hen.name, UITexts.breed_name(Game.data, breed)], "good")


static func give_breed(ui: Node, breed: String) -> void:
	var p: Dictionary = Game.sim.player()
	if p.coops.is_empty():
		return
	SimState.create_animal(Game.sim.state, Game.data, p, p.coops[0].id, {"breed": breed, "origin": "collector"})
	_sync(ui)


## Etap 6.1: fabuła o krok dalej (czekanie → rozmowa, cel → rozmowa z nagrodą).
static func story_step(ui: Node) -> void:
	var farm: Dictionary = Game.sim.player()
	var S: Variant = farm.get("story")
	if not S is Dictionary or not J.truthy(S.on) or S.phase == "end":
		ui.toast("📓 Fabuła jest wyłączona albo już skończona.")
		return
	if S.phase == "goal":
		S.phase = "outro"
	elif S.phase == "wait":
		farm.level = maxf(farm.level, 2.0)
		S.phase = "intro"
	ui.open_panel("story_talk")


## Etap 6.3: konto, zaufanie banku +25 i rata jeszcze dziś (gdy jest kredyt).
static func bank_ready(ui: Node) -> void:
	var farm: Dictionary = Game.sim.player()
	if not farm.get("bank") is Dictionary:
		return
	farm.level = maxf(farm.level, 4.0)
	farm.bank.account = true
	farm.bank.score = minf(100.0, float(farm.bank.score) + 25.0)
	if farm.bank.loan != null:
		farm.bank.loan.due = GameTime.day_of(Game.sim.state.time.minute, Game.data)
	_sync(ui)
	ui.toast("🏦 Konto założone, zaufanie banku +25%s." % (", rata przypada dziś" if farm.bank.loan != null else ""), "good")


## Etap 6.2: każda wieś proponuje umowę i trochę ci ufa.
static func deals_ready(ui: Node) -> void:
	var farm: Dictionary = Game.sim.player()
	if not farm.get("region") is Dictionary:
		return
	farm.level = maxf(farm.level, 2.0)
	var got := 0
	for id in Game.data.region.order:
		farm.region.trust[id] = minf(100.0, float(farm.region.trust.get(id, 0.0)) + 20.0)
		if not farm.region.contracts.has(id) and not farm.region.offers.has(id):
			var o: Variant = Contracts.make_offer(Game.sim.state, Game.data, farm, id)
			if o != null:
				farm.region.offers[id] = o
				got += 1
	_sync(ui)
	ui.toast("✍️ Zaufanie +20 w każdej wsi, nowe propozycje umów: %d." % got, "good")


## Etap 6.1: wszystkie pojazdy i kursy z powrotem w domu.
static func region_ready(ui: Node) -> void:
	var farm: Dictionary = Game.sim.player()
	if not farm.get("region") is Dictionary:
		return
	for id in Game.data.region.vehicles.order:
		if not farm.region.vehicles.has(id):
			farm.region.vehicles.append(id)
	for t in farm.region.trips:
		t.end = Game.sim.state.time.minute + 1.0
	_sync(ui)
	ui.toast("🗺️ Masz wszystkie pojazdy, a kursy zaraz wracają.", "good")


## Etap 7.1: wszystkie warsztaty na wolnych miejscach i po 30 sztuk każdego składnika.
static func workshops_ready(ui: Node) -> void:
	DebugTools.workshops(Game)
	_sync(ui)
	ui.toast("🍲 Warsztaty stoją, składniki w spiżarni.", "good")


## Etap 7.2: AGROMAX otwarty, promocja od dziś, autobus w drodze i wyroby na degustacje.
static func agromax_ready(ui: Node) -> void:
	DebugTools.agromax(Game)
	_sync(ui)
	ui.toast("🏬 AGROMAX działa: promocja, autobus i 60 wyrobów na degustacje.", "good")


## Etap 7.3: plebiscyt i zarządca od razu.
static func potega_ready(ui: Node) -> void:
	DebugTools.potega(Game)
	_sync(ui)
	ui.toast("🏆 Plebiscyt ogłoszony, pan Zenon pracuje.", "good")


## Etap 7.3: przewija do przeglądu komisji (ostatni dzień pory roku, 17:00).
static func potega_review(ui: Node) -> void:
	DebugTools.potega(Game)
	var left: float = preload("res://sim/league.gd").days_left(Game.sim.state, Game.data)
	DebugTools.skip_time(Game, int(left * 1440.0 + 17.0 * 60.0 + 1.0 - fmod(Game.sim.state.time.minute, 1440.0)))
	_sync(ui)


## Etap 7.3: następna droga do potęgi wygrana.
static func potega_win(ui: Node) -> void:
	DebugTools.potega(Game)
	var farm: Dictionary = Game.sim.player()
	for r in Game.data.potega.glory.roads:
		if not farm.glory.roads.has(r.id):
			for s in r.steps:
				farm.glory.steps[s.id] = Game.sim.day()
			break
	var ev := []
	preload("res://sim/glory.gd")._check(Game.sim.state, Game.data, farm, ev)
	Game.sim.emit(ev)
	_sync(ui)


## Etap 7.2: klienci AGROMAX-u we wszystkich wsiach ±20.
static func agromax_share(ui: Node, by: float) -> void:
	var A: Variant = Agromax.of(Game.sim.player())
	if A == null:
		ui.toast("AGROMAX jeszcze nie działa.", "warn")
		return
	for v in A.share:
		A.share[v] = clampf(float(A.share[v]) + by, 0.0, 100.0)
	_sync(ui)
