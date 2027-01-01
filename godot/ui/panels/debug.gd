extends UIPanel
## Panel testowy (F9) – tylko w wersji deweloperskiej (OS.is_debug_build()). Przeskakiwanie czasu, pieniądze, PD,
## zdarzenia, rzadkie wylęgi, etap 4 (pole, obora, pogoda) i etap 5 (starty, pasieka, króliki, scenariusze).

const DH := preload("res://ui/debug_helpers.gd")


func title() -> String:
	return "🧪 Panel testowy (F9)"


func wide() -> bool:
	return true


func _row(parent: Control, items: Array) -> void:
	var r := buttons(parent)
	for it in items:
		r.add_child(button(it[0], it[1], "small"))


func build(b: VBoxContainer) -> void:
	var d := data
	var day := int(d.balance.time.minutesPerDay)
	var cols := UIKit.columns(b, 340.0)
	var s := section("⏩ Czas", cols)
	_row(s, [
		["+1 h", func() -> void: DH.skip(ui, 60)], ["+6 h", func() -> void: DH.skip(ui, 360)],
		["+1 dzień", func() -> void: DH.skip(ui, day)], ["+1 tydzień", func() -> void: DH.skip(ui, day * 7)],
		["Do najbliższego targu", func() -> void: DH.to_next_market(ui)],
		["Prędkość ×16", func() -> void: Game.set_speed(16.0)], ["Prędkość ×64", func() -> void: Game.set_speed(64.0)],
	])
	var s2 := section("🍂 Pora roku", cols)
	var seasons: Array = []
	var i := 0
	for se in d.balance.time.seasons:
		var idx := i
		seasons.append(["%s %s" % [se.icon, se.name], func() -> void: DH.to_season(ui, idx)])
		i += 1
	_row(s2, seasons)
	var s3 := section("🐝 Starty, pasieka, króliki (etap 5)")
	var starts: Array = []
	for id in d.starts.order:
		var sid: String = id
		var st: Dictionary = d.starts.starts[id]
		starts.append(["🆕 Nowa gra: %s %s" % [st.icon, st.name], func() -> void: ui.start_new_game({"mode": "free", "start": sid})])
	_row(s3, starts)
	_row(s3, [
		["🌸 Przewiń do wiosny", func() -> void: _season_day(0, 1)],
		["🐝 Przewiń do rójki", func() -> void: _season_day(0, 5)],
		["🍯 Przewiń do miodobrania", func() -> void: _season_day(1, 4)],
		["🐝 Rójka teraz", func() -> void: DH.swarm_now(ui)],
		["🐝 Szerszenie", func() -> void:
			close()
			Game.sim.force_event("hornets", Game.sim.player_id())],
		["🐇 Króliki: młode teraz", func() -> void: DH.kits_now(ui)],
		["🌳 Odblokuj całe drzewko rozwoju", func() -> void:
			DebugTools.unlock_tree(Game)
			ui.toast("🌳 Całe drzewko rozwoju odblokowane.", "good", 3000)],
		["🧺 Wszystkie gałęzie", func() -> void:
			close()
			DebugTools.all_branches(Game)
			DH._sync(ui)],
	])
	_row(s3, [
		["🗺️ Pokaż seed / kod świata", func() -> void:
			var st := state
			var dev: Variant = player.get("development")
			ui.toast("🗺️ Kod wsi: %s · ziarno: %s · tryb: %s%s · start: %s" % [st.world.get("code") if st.get("world") is Dictionary else "— (klasyczne Kokoszkowo)",
				J.str(st.get("seed", 0)), ui.mode(), (" (%s)" % st.scenario.id) if st.get("scenario") is Dictionary else "", dev.get("start", "?") if dev is Dictionary else "?"], "info", 8000)],
		["🏆 Wygraj scenariusz", func() -> void: DH.scenario_end(ui, "win")],
		["❌ Przegraj scenariusz", func() -> void: DH.scenario_end(ui, "lose")],
	])
	_row(section("🗺️ Okolica i fabuła (etap 6)"), [
		["📓 Fabuła: następny krok", func() -> void: DH.story_step(ui)],
		["🏦 Bank: konto, zaufanie, rata dziś", func() -> void: DH.bank_ready(ui)],
		["✍️ Umowy i zaufanie +20", func() -> void: DH.deals_ready(ui)],
		["🍲 Warsztaty i składniki", func() -> void:
			close()
			DH.workshops_ready(ui)],
		["🏬 AGROMAX: promocja i autobus", func() -> void: DH.agromax_ready(ui)],
		["🏬 Klienci AGROMAX-u +20", func() -> void: DH.agromax_share(ui, 20.0)],
		["🏬 Klienci AGROMAX-u −20", func() -> void: DH.agromax_share(ui, -20.0)],
		["🏆 Plebiscyt i zarządca", func() -> void: DH.potega_ready(ui)],
		["📋 Przewiń do komisji", func() -> void:
			close()
			DH.potega_review(ui)],
		["🛤️ Wygraj drogę do potęgi", func() -> void:
			close()
			DH.potega_win(ui)],
		["🚐 Wszystkie pojazdy, kursy wracają", func() -> void: DH.region_ready(ui)],
	])
	var s4 := section("🎲 Zdarzenia")
	var evs: Array = []
	for id in d.events.defs:
		var eid: String = id
		var def: Dictionary = d.events.defs[id]
		evs.append(["%s %s" % [def.get("icon", ""), def.get("title", id)], func() -> void:
			close()
			Game.sim.force_event(eid, Game.sim.player_id())])
	_row(s4, evs)
	var cols2 := UIKit.columns(b, 340.0)
	var s5 := section("🎁 Prezenty", cols2)
	_row(s5, [
		["+100 zł", func() -> void: player["cash"] = float(player.cash) + 100.0],
		["+300 PD", func() -> void: DH.xp(ui, 300.0)],
		["+1000 PD", func() -> void: DH.xp(ui, 1000.0)],
		["+20 jajek", func() -> void: player.inventory["egg"] = float(player.inventory.get("egg", 0.0)) + 20.0],
		["Kwoka z jajkami", func() -> void: DH.brood(ui)],
		["🌟 Wylęg Złotopióry", func() -> void: DH.rare_hatch(ui, "golden")],
		["👑 Wylęg czubatki", func() -> void: DH.rare_hatch(ui, "crested")],
		["🟢 Kura zielononóżka", func() -> void: DH.give_breed(ui, "greenleg")],
	])
	var s6 := section("🌾 Pole i obora (etap 4)", cols2)
	_row(s6, [
		["🔓 Odblokuj pole i oborę", func() -> void: DH.unlock_farm(ui)],
		["🚜 Daj ciągnik", func() -> void: DH.give_tractor(ui)],
		["🌱 Przyspiesz wzrost upraw", func() -> void: DH.grow(ui, 0.35)],
		["🧺 Żniwa teraz", func() -> void: DH.grow(ui, 1.0)],
		["⛈️ Burza", func() -> void: DH.weather(ui, "storm")],
		["🔥 Susza", func() -> void: DH.weather(ui, "drought")],
		["🌨️ Grad", func() -> void: DH.weather(ui, "hail")],
		["🐮 Krowa rodzi", func() -> void: DH.cow_birth(ui)],
		["🏭 Rozbudowane gospodarstwo", func() -> void: DH.big_farm(ui)],
	])
	var s7 := section("🩺 Interfejs")
	_row(s7, [
		["Dziennik problemów", func() -> void: ui.open_panel("problems")],
		["Test błędu (toast)", func() -> void: push_error("Test: błąd z panelu F9")],
		["Okno w kolejce", func() -> void: ui.message("🧪 Test kolejki", "To okno czekało w kolejce, aż zamkniesz poprzednie.", "OK", Callable(), true)],
	])
	note(b, "Panel dla testów – nie psuje zapisu, ale gra przestaje być uczciwa 😉")


func _season_day(season: int, day_in: int) -> void:
	close()
	DebugTools.skip_to_season_day(Game, season, day_in, 7.0)
	DH._sync(ui)
