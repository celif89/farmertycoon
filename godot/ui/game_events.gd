extends RefCounted
## Reakcje interfejsu na zdarzenia symulacji (main.js → onSimEvent + branchWorld.js → branchEvent):
## komunikaty, lecące jajka i monety, konfetti, okna do kolejki (awans, cel, zdarzenie, bankructwo, koniec scenariusza)
## i zwalnianie gry przy ważnych sprawach. Do tego klik w świecie (onWorldClick) i sprawy do załatwienia („Na dziś”).
## Efekty 3D (piórka, iskry) robi sam widok – tu tylko to, co dotyczy interfejsu.

const BranchActions := preload("res://ui/branch_actions.gd")
const Story := preload("res://sim/story.gd")
const Agromax := preload("res://sim/agromax.gd")
const League := preload("res://sim/league.gd")
const Glory := preload("res://sim/glory.gd")
const Manager := preload("res://sim/manager.gd")

## Ważne zdarzenia gracza: przerywają „Przewiń do…” i zwalniają grę do ×1 (main.js → IMPORTANT).
const IMPORTANT := {
	"levelUp": "nowy poziom!", "rareHatched": "wykluło się coś rzadkiego!", "henBroody": "kura została kwoką",
	"auctionAnnounced": "licytacja działki", "goalCompleted": "cel osiągnięty", "farmBankrupt": "bankructwo",
	"tractorBroken": "ciągnik się zepsuł", "calfBorn": "urodziło się cielę", "pigletsBorn": "urodziły się prosięta",
	"helperQuit": "pomocnik odchodzi", "weatherDamage": "szkody w uprawach", "cropLost": "uprawa zmarzła",
	"scenarioEnded": "koniec scenariusza", "storyTalk": "ktoś chce z tobą porozmawiać",
	"leagueReview": "była komisja", "leagueYear": "koniec plebiscytu", "gloryWon": "zwycięstwo!",
}

## Zdarzenia z decyzją gracza – czekają w „Na dziś” (🔔 Sprawy do załatwienia).
const PENDING_DEFS := ["disease", "wholesaler", "festival", "roofHen", "collector", "cowEscape", "drought", "harvestBreakdown",
	"flies", "dozynki", "hornets", "rabbitEscape", "honeyFestival"]

var ui: Node
var _rng := RandomNumberGenerator.new()
var _mute := false # drobna robota zarządcy (etap 7.3) – mówi o niej raport, nie dymki


func _init(root: Node) -> void:
	ui = root
	_rng.randomize()


func _d() -> Dictionary:
	return Game.data


func _player() -> Dictionary:
	return Game.sim.player()


func _pid() -> String:
	return Game.sim.player_id()


func _owner(fid: Variant) -> String:
	var f: Variant = Game.sim.farm(fid) if fid != null else null
	return f.owner if f is Dictionary else "sąsiad"


func _toast(text: String, kind: String = "info", ms: int = 3600, quiet: bool = false) -> void:
	if not _mute:
		ui.toast(text, kind, ms, quiet)


func _center(dy: float = 0.0) -> Vector2:
	var s: Vector2 = ui.size
	return Vector2(s.x / 2.0, s.y / 2.0 + dy)


func _fx() -> Node:
	return ui.fx


## Punkt na ekranie (Vector2) dla obiektu albo null, gdy niewidoczny.
func _at(what: Variant) -> Variant:
	var p: Variant = ui.screen_pos(what)
	if p is Dictionary and p.visible:
		return p.pos
	return null


func _item_name(item: Variant) -> String:
	var it: Variant = _d().items.get(str(item))
	return it.name if it is Dictionary else str(item)


func _item_icon(item: Variant) -> String:
	var it: Variant = _d().items.get(str(item))
	return it.get("icon", "") if it is Dictionary else ""


# ---------- sprawy do załatwienia ----------

func pending_events() -> Array:
	if Game.sim == null:
		return []
	var pid := _pid()
	var out: Array = []
	for a in Game.sim.state.events.active:
		var fid: Variant = a.get("farmId")
		var ok: bool = fid == pid or (fid == null and not a.get("decided", []).has(pid))
		if ok and PENDING_DEFS.has(a.defId):
			out.append(a)
	return out


func open_pending_event() -> void:
	var list := pending_events()
	if list.is_empty():
		return
	var act: Dictionary = list[0]
	if act.defId == "collector":
		open_collector()
		return
	var d := _d()
	var def: Dictionary = d.events.defs[act.defId]
	var text: String = {
		"wholesaler": "Hurtownik czeka: %s jajek po %s." % [J.str(act.get("qty", 0)), UITexts.zl(act.get("price", 0))],
		"roofHen": "Kura wciąż siedzi na dachu kościoła! Kliknij ją.",
		"festival": "Festyn! Zgłaszasz kurę do konkursu?",
		"cowEscape": "Sąsiad wciąż czeka na rozliczenie za kapustę, którą zjadła twoja krowa.",
		"drought": "Susza! Beczkowóz może podlać zagony.",
		"harvestBreakdown": "Ciągnik stoi zepsuty w środku żniw. Co robimy?",
		"flies": "Muchy męczą krowy – mleka coraz mniej.",
		"dozynki": "Dożynki! Zgłaszasz dynię i krowę do konkursów?",
		"hornets": "Szerszenie wciąż polują przy ulach. Co robimy?",
		"rabbitEscape": "Królik wciąż siedzi w kapuście sąsiada!",
		"honeyFestival": "Święto miodu! Zgłaszasz swój miód do konkursu? (wyniki o 15:00)",
	}.get(act.defId, "Kury chorują. Wezwać weterynarza?")
	ui.open_panel("event", {"e": {"type": "eventHappened", "defId": act.defId, "eventId": act.id, "title": def.get("title"), "icon": def.get("icon"),
		"text": text, "qty": act.get("qty"), "price": act.get("price"), "fine": act.get("fine"), "vetPrice": d.balance.shop.vetPrice}})


# ---------- otwieranie okien (main.js → openRabbits, openPigPen, openBranch…) ----------

func open_collector() -> void:
	ui.open_panel("collector")
	if ui.view != null and ui.view.has_method("focus_on"):
		ui.view.call("focus_on", "van", 30.0)


func open_rabbits(opts: Dictionary = {}) -> void:
	var p := _player()
	var b: Variant = null
	if opts.get("animalId") != null:
		for a in p.get("livestock", []):
			if a.id == opts.animalId:
				b = Livestock.find_building(p, a.get("buildingId"))
	if b == null:
		for x in p.get("buildings", []):
			if _d().buildings.get(x.type, {}).get("species") == "rabbit":
				b = x
				break
	if b == null:
		ui.open_panel("build")
		return
	var args := opts.duplicate()
	args["id"] = b.id
	ui.open_panel("rabbits", args)


func open_pig_pen() -> void:
	var p := _player()
	var b: Variant = null
	for x in p.get("buildings", []):
		if x.type == "pigPen":
			b = x
			break
	if b == null:
		for x in p.get("buildings", []):
			if _d().buildings.get(x.type, {}).get("species") == "pig":
				b = x
				break
	if b == null:
		ui.open_panel("build")
	else:
		ui.open_panel("building", {"id": b.id})


## Zeszyt dziadka (📓, Z): gdy ktoś czeka na rozmowę – od razu rozmowa, inaczej zeszyt.
func open_story() -> void:
	var S: Variant = Story.running(_player())
	if S != null and ["intro", "outro"].has(S.phase) and not ui.windows.is_open("story_talk"):
		ui.open_panel("story_talk")
	else:
		ui.toggle_panel("story")


## Szybkie przyciski gałęzi w HUD (🥕 🐇 🐷 🐝 🍎 🧺 🚧).
func open_branch(kind: String) -> void:
	match kind:
		"garden":
			ui.toggle_panel("garden")
		"rabbits":
			open_rabbits()
		"pigPen":
			open_pig_pen()
		"apiary":
			ui.toggle_panel("apiary")
		"orchard":
			ui.toggle_panel("orchard")
		"stand":
			ui.open_panel("stand")
		"workshop":
			ui.toggle_panel("workshop")
		"agromax", "league", "manager":
			ui.toggle_panel(kind)
		"holding":
			ui.open_panel("holding")


# ---------- klik w świecie (main.js → onWorldClick) ----------

func world_click(info: Dictionary) -> void:
	var pid := _pid()
	var mine: bool = info.get("farmId") == pid
	var p := _player()
	var d := _d()
	match str(info.get("type", "")):
		"coop":
			if mine:
				ui.open_panel("coop", {"id": info.id})
			else:
				_toast("To kurnik: %s. Podglądać można, ruszać nie! 😉" % _owner(info.get("farmId")))
		"shop", "krysia":
			ui.open_panel("shop")
		"market":
			ui.open_panel("market")
		"board":
			ui.open_panel("board")
		"roofHen":
			var act: Variant = null
			for a in Game.sim.state.events.active:
				if a.defId == "roofHen" and a.get("henId") == info.get("id"):
					act = a
			if act != null and mine:
				ui.dispatch({"type": "eventChoice", "eventId": act.id, "choice": "rescue"})
			else:
				_toast("To nie twoja kura – niech właściciel sam ją ściąga! 😄")
		"hen":
			var v: Node = ui.view
			var hens: Variant = v.call("layer", "hens") if v != null and v.has_method("layer") else null
			var pos: Variant = hens.call("poke", info.id) if hens != null and hens.has_method("poke") else null
			if pos != null:
				var at: Variant = _at(pos)
				if at != null:
					_fx().call("speech", UITexts.HEN_CLUCKS[_rng.randi() % UITexts.HEN_CLUCKS.size()], at)
			if mine:
				ui.open_panel("hen", {"id": info.id})
		"plot":
			ui.open_panel("plot", {"id": info.get("plotId", info.get("id"))})
		"collector":
			open_collector()
		"helper":
			ui.open_panel("helper")
		"bed":
			var bed: Variant = Fields.find_bed(p, info.get("id")) if mine else null
			if bed is Dictionary and bed.get("garden", false):
				ui.open_panel("garden", {"bedId": info.id})
			elif mine:
				ui.open_panel("field", {"plotId": info.get("plotId"), "bedId": info.id})
			else:
				_toast("To pole: %s." % _owner(info.get("farmId")))
		"meadow":
			if mine:
				ui.open_panel("field", {"plotId": info.get("plotId")})
		"building":
			if mine:
				ui.open_panel("building", {"id": info.id})
			else:
				var kind: Variant = info.get("kind")
				var nm: String = d.buildings[kind].name.to_lower() if kind != null and d.buildings.has(kind) else "budynek"
				_toast("To %s: %s." % [nm, _owner(info.get("farmId"))])
		"beast":
			if mine:
				var rabbit := false
				for a in p.get("livestock", []):
					if a.id == info.id and a.species == "rabbit":
						rabbit = true
				if rabbit:
					open_rabbits({"animalId": info.id})
				else:
					ui.open_panel("beast", {"id": info.id})
		"tree":
			if mine:
				ui.open_panel("orchard", {"treeId": info.id})
			else:
				_toast("To drzewo: %s. Cudzych owoców nie zrywamy! 🍎" % _owner(info.get("farmId")))
		"feature":
			if mine:
				ui.open_panel("feature", {"id": info.id})
			else:
				_toast("To %s: %s." % [UITexts.feature_info(d, info.get("kind")).get("name", ""), _owner(info.get("farmId"))])
		"scraps":
			if mine:
				BranchActions.collect_scraps(ui, info.get("houseId"))
			else:
				_toast("Te resztki sąsiedzi wystawili dla innej świnki. 🐷")
		"swarm":
			if mine:
				BranchActions.catch_swarm(ui)
			else:
				_toast("To rój z pasieki: %s. Niech sam go łapie! 🐝" % _owner(info.get("farmId")))
		"tractor":
			if mine:
				ui.open_panel("field")
		"town":
			ui.open_panel("town")
		"agromax":
			if Agromax.of(p) != null:
				ui.open_panel("agromax")
			else:
				_toast("🪧 AGROMAX. Wielkie litery, a kury i tak nie umieją czytać.")
		"monument":
			ui.open_panel("league", {"tab": "roads"})
		"regionTrip":
			ui.open_panel("region", {"village": info.get("village", "")})
		"milkCans":
			if mine:
				ui.open_panel("farm", {"tab": "milk"})


# ---------- zdarzenia symulacji (main.js → onSimEvent) ----------

func handle(e: Dictionary) -> void:
	if Game.sim == null:
		return
	var pid := _pid()
	var fid: Variant = e.get("farmId")
	var mine: bool = fid == null or fid == pid
	var t: String = e.get("type", "")
	_mute = J.truthy(e.get("byManager")) and not IMPORTANT.has(t)
	branch_event(e)
	if mine and IMPORTANT.has(t):
		ui.attention(IMPORTANT[t])
	if (t == "eventHappened" or t == "eventForewarned") and not J.truthy(e.get("minor")) and (mine or (e.get("defId") == "fox" and fid == pid)):
		ui.attention(e.get("title") if e.get("title") != null else "zdarzenie we wsi")
	if t == "orderNew" and J.truthy(e.get("urgent")) and not Game.skip.is_empty():
		Game.stop_skip("pilne zamówienie we wsi")
	if not Game.skip.is_empty() and t == "broodHatched" and mine and Game.skip.get("kind") != "hatch":
		Game.stop_skip("pisklęta się wykluły")
	_handle_main(e, t, mine, pid)
	_mute = false


func has_league() -> bool:
	return Game.sim != null and League.of(_player()) != null


func _fly_cash(total: float, from: Vector2, coins: int, burst: float = 40.0) -> void:
	ui.hold.cash += total
	var per := total / float(coins)
	var each := func() -> void:
		ui.hold.cash = maxf(0.0, float(ui.hold.cash) - per)
		ui.hud.call("bump", "cash")
	var done := func() -> void: ui.hold.cash = 0.0
	_fx().call("fly", "coin", from, ui.hud.call("anchor", "cash"), coins, each, done, burst)


func _handle_main(e: Dictionary, t: String, mine: bool, pid: String) -> void:
	var d := _d()
	var state: Dictionary = Game.sim.state
	match t:
		"dayStarted":
			Game.save_game()
			if J.truthy(e.get("seasonChanged")):
				for s in d.balance.time.seasons:
					if s.id == e.get("season"):
						_toast("%s Zaczyna się %s!" % [s.icon, str(s.name).to_lower()], "good", 4000)
		"eggsCollected":
			if not mine:
				return
			var from: Variant = _at("nest:%s" % e.get("coopId"))
			if from == null:
				from = _at(e.get("coopId"))
			if from != null:
				var count := int(e.get("count", 0))
				if count <= 0:
					return
				ui.hold.eggs += count
				var per := ceilf(float(count) / float(mini(count, 14)))
				var each := func() -> void:
					ui.hold.eggs = maxf(0.0, float(ui.hold.eggs) - per)
					ui.hud.call("bump", "eggs")
				var done := func() -> void: ui.hold.eggs = 0.0
				_fx().call("fly", "egg", from, ui.hud.call("anchor", "eggs"), count, each, done)
		"sold":
			if not mine:
				return
			var total := float(e.get("total", 0.0))
			var coins := clampi(int(J.round(total)), 2, 12)
			var from: Variant = _at("market") if e.get("place") == "market" else null
			var origin: Vector2 = from if from != null else _center(-80)
			_fx().call("float_text", "+" + UITexts.zl(total), origin - Vector2(0, 40), "good")
			_fly_cash(total, origin, coins, 90.0)
			if J.truthy(e.get("limited")):
				_toast("Krysia wzięła tylko część – dzienny limit skupu.", "warn")
			if J.truthy(e.get("auto")):
				var fee := float(e.get("fee", 0.0))
				_toast("🤖 %s sprzedał do skupu: %s %s ×%s za %s%s." % ["Pośrednik" if fee > 0.0 else "Pomocnik", _item_icon(e.item), _item_name(e.item), J.str(e.qty), UITexts.zl(total),
					(" (prowizja %s)" % UITexts.zl(fee)) if fee > 0.0 else ""], "info", 4000, true)
		"stallListed":
			if mine and J.truthy(e.get("auto")):
				_toast("🤖 Na stragan trafiło: %s %s ×%s (automatyczna sprzedaż)." % [_item_icon(e.item), _item_name(e.item), J.str(e.qty)], "info", 3500, true)
		"autoSellSet":
			if mine:
				_toast(("🤖 Ustawiono: %s – zostaw %s, nadwyżkę %s." % [_item_name(e.item), J.str(e.get("keep", 0)), "na targ" if e.to == "market" else "do skupu"]) if J.truthy(e.get("to"))
					else "🤖 Wyłączono automatyczną sprzedaż: %s." % _item_name(e.item), "good", 3000)
		"bought":
			if not mine:
				return
			ui.hud.call("bump", "feed")
			_fx().call("float_text", "−" + UITexts.zl(e.get("total", 0.0)), _center(-120))
			if J.truthy(e.get("credit")):
				_toast("📒 Na zeszyt u Krysi – pamiętaj, żeby wyjść na plus!", "warn")
		"feederFilled":
			if mine:
				_toast("🌾 Wsypano %s paszy do karmnika." % ("1 worek" if float(e.get("bags", 0)) == 1.0 else "%s worki" % J.str(e.get("bags", 0))), "good", 2200)
		"henBought":
			if not mine:
				return
			var hen: Variant = _find_hen(e.get("henId"))
			ui.hud.call("bump", "hens")
			var name: String = hen.name if hen != null else ""
			_toast(("🐓 Nowy kogut: %s! Rano obudzi całą wieś." % name) if J.truthy(e.get("rooster"))
				else "🐣 Nowa kura: %s! (%s)" % [name, UITexts.animal_kind(d, hen) if hen != null else ""], "good", 3500)
		"eggsSpoiled":
			if mine:
				_toast("🤢 %s" % ("Gniazdo pełne – jajko się zmarnowało" if e.get("reason") == "nestFull" else "%s się zepsuło. Zbieraj częściej!" % UITexts.n_eggs(float(e.get("count", 0)))), "warn")
		"henSad":
			if mine:
				var hen: Variant = _find_hen(e.get("henId"))
				_toast("😢 %s jest bardzo smutna – nie jadła od 3 dni! Nasyp paszy." % (hen.name if hen != null else "Kura"), "error", 5000)
		"henBroody":
			if mine:
				var hen: Variant = _find_hen(e.get("henId"))
				var eggs := float(e.get("eggs", 0))
				_toast("🐔 %s została kwoką i %s!" % [hen.name if hen != null else "Kura", ("wysiaduje %s" % UITexts.n_eggs(eggs)) if eggs > 0.0 else "czeka na jajka"], "good", 4500)
		"broodHatched", "incubatorHatched":
			if mine:
				var chicks := float(e.get("chicks", 0))
				_toast(("🐥 Pip-pip! Wykluło się %s z %s jajek!" % [J.str(chicks), J.str(e.get("eggs", 0))]) if chicks > 0.0
					else "🥚 Z %s jajek nic się nie wykluło… Bez koguta i prześwietlenia to loteria." % J.str(e.get("eggs", 0)), "good" if chicks > 0.0 else "warn", 5000)
		"chickGrown":
			if mine:
				_toast("🐔 Pisklę dorosło: %s – %s!" % ["to kogut" if e.get("sex") == "rooster" else "to kurka", e.get("name", "")], "good")
		"eggsCandled":
			if mine:
				_toast("🔦 Zapłodnione: %s z %s. Możesz je odłożyć pod kwokę." % [J.str(e.get("fertile", 0)), J.str(e.get("total", 0))], "good")
		"eggsToHatch":
			if mine:
				_toast("🥚 %s %s. Wylęg za ok. 3 dni." % [UITexts.n_eggs(float(e.get("count", 0))), "w inkubatorze" if e.get("target") == "incubator" else "pod kwoką"], "good")
		"animalMoved":
			if mine:
				var a: Variant = _find_hen(e.get("animalId"))
				var idx := -1
				var coops: Array = _player().coops
				for i in coops.size():
					if coops[i].id == e.get("coopId"):
						idx = i
				_toast("➡️ %s przeprowadza się do kurnika %d." % [a.name if a != null else "Zwierzę", idx + 1], "info", 2200)
		"waterEmpty":
			if mine:
				_toast("💧 Poidło puste! Bez wody kury niosą się gorzej.", "warn", 4000)
		"coopCleaned":
			if mine:
				_toast("🧹 Pomocnik posprzątał kurnik." if J.truthy(e.get("byHelper")) else "🧹 Czysto! Świeża słoma pachnie latem.", "good", 2200, J.truthy(e.get("byHelper")))
		"waterRefilled":
			if mine and not J.truthy(e.get("byHelper")):
				_toast("💧 Poidło pełne.", "good", 1800)
		"rareHatched":
			if not mine:
				return
			var b: Dictionary = Breeds.breed_def(d, e.breed)
			var r: Dictionary = UITexts.rarity_info(d, e.breed)
			var legendary: bool = e.get("rarity") == "legendary"
			_fx().call("confetti", 160 if legendary else 60)
			if ui.view != null and ui.view.has_method("focus_on"):
				ui.view.call("focus_on", e.get("coopId"), 18.0)
			var tail: String = "Cała wieś przyszła zobaczyć to cudo! Złotopióra znosi złote jajka." if legendary else ("Sąsiedzi zaglądają przez płot – takiej kury tu dawno nie było!" if e.get("rarity") == "rare" else "Jej jajka są rasowe i droższe. Kolekcjoner też chętnie kupi.")
			ui.message("%s %s pisklę!" % ["🌟" if legendary else "✨", r.name], "Wykluła się %s%s %s Zapisano w Księdze kur." % [b.get("name", ""), " – rzadsza niż rodzice! Dobra krew się odezwała." if J.truthy(e.get("upgraded")) else ".", tail], "Wspaniale!", Callable(), true)
		"orderNew":
			if float(_player().get("level", 1)) >= 2.0 or state.orders.active.size() <= 3:
				_toast("📜 Nowe zamówienie: %s%s" % [e.get("client", ""), " (pilne!)" if J.truthy(e.get("urgent")) else ""], "info", 2600, Game.speed > 2.0)
		"orderAccepted":
			if not mine:
				_toast("📜 %s – przyjęte zamówienie: %s." % [_owner(e.get("farmId")), e.get("client", "")], "info", 2500, true)
		"orderDone":
			if mine:
				var total := float(e.get("total", 0.0))
				_fx().call("float_text", "+" + UITexts.zl(total), _center(-100), "good")
				_fly_cash(total, _center(-60), 8)
				_toast("✅ %s dziękuje! Zamówienie zrealizowane (%s)." % [e.get("client", ""), UITexts.zl(total)], "good", 3500)
			else:
				_toast("📜 %s – zrealizowane zamówienie: %s." % [_owner(e.get("farmId")), e.get("client", "")], "info", 2500, true)
		"orderFailed":
			if mine:
				_toast("⌛ Zamówienie przepadło: %s czekał(a) na próżno. Reputacja trochę spadła." % e.get("client", ""), "error", 5000)
		"auctionAnnounced":
			_toast("🔨 Sołtys ogłasza licytację: %s (cena wywoławcza ok. %s). Koniec za %s dni." % [e.get("name", ""), UITexts.zl(J.round(float(e.get("price", 0.0)) * float(d.balance.land.auctionMinFactor))), J.str(d.balance.land.auctionNoticeDays)], "info", 6000)
		"bidPlaced":
			var auc: Variant = state.land.get("auction")
			if not mine and auc is Dictionary and auc.get("bids", {}).get(pid) != null:
				_toast("🔨 %s przebija: %s!" % [_owner(e.get("farmId")), UITexts.zl(e.get("amount", 0.0))], "warn", 3500)
		"auctionWon":
			var won: bool = e.get("farmId") == pid
			_toast(("🎉 Licytacja wygrana! %s należy do ciebie (%s)." % [e.get("name", ""), UITexts.zl(e.get("price", 0.0))]) if won
				else "🔨 %s wygrywa licytację: %s za %s." % [_owner(e.get("farmId")), e.get("name", ""), UITexts.zl(e.get("price", 0.0))], "good" if won else "info", 6000)
			if won:
				_fx().call("confetti", 50)
		"auctionFailed":
			_toast("🔨 Nikt nie licytował: %s wraca do zwykłej sprzedaży." % e.get("name", ""), "info", 4000, true)
		"plotBought":
			if mine:
				_toast("🗺️ Nowa działka: %s! Postaw na niej kurnik (B)." % e.get("name", ""), "good", 5000)
				if ui.view != null and ui.view.has_method("focus_on"):
					ui.view.call("focus_on", "plot:%s" % e.get("plotId"), 50.0)
			else:
				_toast("🗺️ Działka „%s” ma nowego właściciela: %s." % [e.get("name", ""), _owner(e.get("farmId"))], "info", 4000)
		"helperHired":
			if mine:
				_toast("👨‍🌾 %s zaczyna u ciebie pracę! Zaznacz w oknie pomocnika, czym ma się zajmować." % e.get("name", ""), "good", 5000)
			else:
				_toast("👨‍🌾 %s pracuje teraz u: %s." % [e.get("name", ""), _owner(e.get("farmId"))], "info", 3000, true)
		"helperFired":
			if mine:
				_toast("👋 %s już u ciebie nie pracuje." % e.get("name", ""))
		"helperAbsent":
			if mine:
				_toast("😴 %s dziś nie przyjdzie: %s." % [e.get("name", ""), e.get("reason", "")], "warn", 4000)
		"collectorBought":
			if mine:
				_toast("🚐 Kupiono od kolekcjonera: %s (%s)." % [UITexts.breed_name(d, e.get("breed")), UITexts.zl(e.get("price", 0.0))], "good")
		"collectorSold":
			if mine:
				_toast("🚐 Kolekcjoner zabiera %s (%s) i płaci %s." % [e.get("name", ""), UITexts.breed_name(d, e.get("breed")), UITexts.zl(e.get("total", 0.0))], "good")
		"coopUpgraded":
			if mine:
				_toast("🔨 Kurnik rozbudowany do poziomu %s!" % J.str(e.get("level", 1)), "good")
		"coopBuilt":
			if mine:
				_toast("🏗️ Nowy kurnik stoi! Kup kury, żeby go zapełnić.", "good")
		"upgradeBought":
			if mine:
				var it: Variant = d.items.get(str(e.get("item")))
				_toast("%s Kupiono: %s." % [it.get("icon", "✔") if it is Dictionary else "✔", it.name if it is Dictionary else str(e.get("item"))], "good")
		"skillLearned":
			if mine:
				_toast("🌳 Nowa umiejętność: %s!" % e.get("name", ""), "good")
		"firstTime":
			if mine:
				_fx().call("float_text", "⭐ %s! +%s PD" % [e.get("title", ""), J.str(d.progression.xp.firstTime)], _center(-160), "good")
		"levelUp":
			if mine:
				_fx().call("confetti", 80)
				ui.hud.call("bump", "level")
				ui.enqueue_panel("levelup", {"e": e})
		"storyTalk":
			if mine:
				var ph: String = e.phase
				var cid: String = e.chapter
				ui.enqueue_panel("story_talk", {}, "story:%s:%s" % [cid, ph], func() -> bool:
					var S: Variant = Story.running(_player()) if Game.sim != null else null
					return S != null and S.chapter == cid and S.phase == ph)
		"storyChapterDone":
			if mine:
				_fx().call("confetti", 60)
				_toast("📓 Nowa kartka w zeszycie: %s!%s" % [e.title, " Zielononóżka czeka w kurniku." if e.gift == "hen" else ""], "good", 5000)
		"tripStarted":
			if mine:
				var v: Dictionary = d.region.villages[e.trip.village]
				_toast("%s %s jedzie %s. Powrót o %s." % [d.region.vehicles[e.trip.vehicle].icon, "Woźnica" if e.trip.auto else d.region.vehicles[e.trip.vehicle].name, v.to, GameTime.format_clock(e.trip.end, d)], "info", 3500, J.truthy(e.trip.auto))
		"tripReturned":
			if mine:
				var total := float(e.trip.total)
				var where: String = d.region.villages[e.trip.village].where
				var got: Array = []
				for i in e.got:
					got.append("%s %s ×%s" % [_item_icon(i), _item_name(i), J.str(e.got[i])])
				if total > 0.0:
					_fx().call("float_text", "+" + UITexts.zl(total), _center(-120), "good")
					_fly_cash(total, _center(-80), clampi(int(total / 10.0), 3, 12), 90.0)
				_toast("%s Kurs wrócił%s%s%s%s." % [d.region.vehicles[e.trip.vehicle].icon, ": %s %s" % [UITexts.zl(total), where] if total > 0.0 else "", " (w tym premia %s)" % UITexts.zl(e.trip.bonus) if e.trip.has("bonus") else "", (" · przywiózł: " + ", ".join(got)) if got.size() > 0 else "",
					" · nie wszystko się zmieściło, oddano %s" % UITexts.zl(e.refund) if float(e.refund) > 0.0 else ""], "good", 5000)
		"routeSkipped":
			if mine:
				_toast("🔁 Stały kurs %s dziś nie pojechał: %s" % [d.region.villages[e.village].to, UITexts.error_text(e.error) if e.has("error") else "za mało towaru, nie opłaca się."], "info", 3500, true)
		"regionNeed":
			if mine:
				var v: Dictionary = d.region.villages[e.village]
				var have: bool = float(J.nz(_player().inventory.get(e.item), 0.0)) >= 1.0
				_toast("🗺️ %s brakuje towaru: %s %s. Płacą o %d%% więcej!" % [str(v.where).left(1).to_upper() + str(v.where).substr(1), _item_icon(e.item), _item_name(e.item).to_lower(), int(round((float(d.region.need.factor) - 1.0) * 100.0))], "good" if have else "info", 5000, not have)
		"bankOpen":
			if mine:
				_toast("🏦 Bank w miasteczku zaprasza! Możesz założyć konto i wziąć kredyt na rozbudowę.", "good", 6000)
		"accountOpened":
			if mine:
				_toast("🏦 Konto założone. Pan Ignacy przybił pieczątkę.", "good", 4000)
		"bankTier":
			if mine:
				var bt: Dictionary = d.bank.tiers[int(e.tier)]
				_toast("%s Bank ufa ci bardziej: %s. Większe kredyty, niższe odsetki." % [bt.icon, bt.name], "good", 5000)
		"loanTaken":
			if mine:
				_fly_cash(float(e.amount), _center(-80), 8, 90.0)
				_toast("🏦 Kredyt %s na koncie. Pierwsza rata %s, %s." % [UITexts.zl(e.amount), UITexts.zl(e.first), UITexts.due_text(d.bank.every)], "good", 5000)
		"loanRemind":
			if mine:
				_toast("🏦 Rata %s: %s o %s:00.%s" % [UITexts.zl(e.sum), "dziś" if e.today else "jutro", J.str(d.bank.dueHour), "" if e.enough else " Na razie brakuje pieniędzy."], "info" if e.enough else "warn", 5000, e.enough)
		"loanPaid":
			if mine:
				_toast("🏦 Rata %s zapłacona.%s" % [UITexts.zl(e.sum), " Zostało %s." % UITexts.zl(e.left) if float(e.left) > 0.0 else ""], "info", 4000)
		"loanRepaid":
			if mine:
				_toast("🏦 Oddane do banku: %s." % UITexts.zl(e.amount), "good", 3500)
		"loanDone":
			if mine:
				_fx().call("confetti", 50)
				_toast("🎉 Kredyt spłacony w całości!", "good", 5000)
		"loanLate":
			if mine:
				_toast("⏳ Zabrakło pieniędzy na ratę %s. Bank poczeka jeszcze %s." % [UITexts.zl(e.sum), UITexts.n_days(d.bank.graceDays)], "warn", 6000)
		"loanExtended":
			if mine:
				_toast("🏦 Rata przesunięta o %s, opłata %s. Nic złego się nie stało, tylko kredyt potrwa dłużej." % [UITexts.n_days(d.bank.every), UITexts.zl(e.fee)], "warn", 6000)
		"billPaid":
			if mine and float(e.left) > 0.0:
				_toast("📓 Wpłacone %s, zostało %s." % [UITexts.zl(e.amount), UITexts.zl(e.left)], "good", 3500)
		"billDone":
			if mine:
				_fx().call("confetti", 40)
				_toast("🎉 %s: wszystko wpłacone!" % e.title, "good", 5000)
		"trustTier":
			if mine:
				_fx().call("confetti", 30)
				var tr: Dictionary = d.region.trust.tiers[int(e.tier)]
				_toast("%s %s: %s! %s" % [tr.icon, d.region.villages[e.village].name, tr.name, "Wieś będzie ci proponować umowy." if int(e.tier) == 1 else "Lepsze ceny i większe umowy."], "good", 5000)
		"contractOffer":
			if mine:
				_toast("✍️ %s: propozycja umowy na %s %s. Zajrzyj do okolicy (🗺️)." % [d.region.villages[e.village].name, _item_icon(e.item), _item_name(e.item).to_lower()], "good", 5000)
		"contractSigned":
			if mine:
				_toast("📜 Umowa podpisana: %s. Pierwsza dostawa %s." % [d.region.villages[e.village].name, UITexts.due_text(e.contract.every)], "good", 4000)
		"contractPart":
			if mine:
				_toast("📜 %s: dostawa %s z %s odhaczona." % [d.region.villages[e.village].name, J.str(e.k), J.str(e.times)], "good", 4000)
		"contractDone":
			if mine:
				_fx().call("confetti", 50)
				_toast("🎉 %s: umowa dotrzymana! Premia %s jedzie do domu." % [d.region.villages[e.village].name, UITexts.zl(e.bonus)], "good", 5000)
		"contractRemind":
			if mine:
				_toast("📜 %s czeka na dostawę: %s %s, termin: %s." % [d.region.villages[e.village].name, _item_icon(e.item), UITexts.qty_text(e.item, e.left), "dziś" if e.today else "jutro"], "warn" if e.today else "info", 5000)
		"contractLate":
			if mine:
				_toast("⏳ %s: dostawa się spóźnia. Poczekają jeszcze %s, potem umowa przepadnie." % [d.region.villages[e.village].name, UITexts.n_days(d.region.contract.graceDays)], "warn", 6000)
		"contractBroken":
			if mine:
				_toast("📜 %s: umowa zerwana. Zaufanie spadło, ale da się je odbudować." % d.region.villages[e.village].name, "warn", 5000)
		"vehicleBought":
			if mine:
				_toast("%s Masz nowy pojazd: %s!" % [d.region.vehicles[e.vehicle].icon, e.name], "good", 4000)
		"goalCompleted":
			if mine:
				_fx().call("confetti", 50)
				ui.message("🎉 %s!" % e.get("title", ""), str(e.get("message", "")), "Hura!", Callable(), true)
		"eventForewarned":
			if mine:
				var eid: Variant = e.get("eventId")
				var still := func() -> bool: return Game.sim != null and Game.sim.state.events.scheduled.any(func(x: Dictionary) -> bool: return x.id == eid)
				ui.enqueue_panel("event", {"e": e}, "fw:%s" % str(eid), still)
		"eventHappened":
			if J.truthy(e.get("minor")):
				if mine:
					_toast("%s %s" % [e.get("icon", "📯") if e.get("icon") != null else "📯", e.get("text", "")], "info", 4500)
				return
			if mine:
				var eid: Variant = e.get("eventId")
				var needs: bool = state.events.active.any(func(a: Dictionary) -> bool: return a.id == eid)
				var still := func() -> bool: return Game.sim != null and Game.sim.state.events.active.any(func(a: Dictionary) -> bool: return a.id == eid)
				ui.enqueue_panel("event", {"e": e}, "ev:%s:%s" % [str(eid), str(e.get("farmId"))], still if needs else Callable())
			elif e.get("defId") == "fox":
				_toast("🦊 %s" % e.get("text", ""), "warn", 4500)
		"eventExpired", "eventResolved":
			if mine and e.get("text") != null and t == "eventExpired":
				_toast(e.text, "warn", 5000)
			if mine and t == "eventResolved" and e.get("defId") == "roofHen":
				ui.message("⛪ Uratowana!", str(e.get("text", "")), "Hura!", Callable(), true)
		"contestResult":
			if J.truthy(e.get("playerEntered")) or e.get("winnerFarmId") == pid:
				ui.message("%s %s" % [e.get("icon", ""), e.get("title", "")], str(e.get("text", "")), "Hura!" if e.get("winnerFarmId") == pid else "Następnym razem!", Callable(), true)
		"farmBankrupt":
			# w scenariuszu bankructwo kończy scenariusz – pokaże to ekran końca, nie okno bankructwa
			if mine and ui.mode() != "scenario":
				ui.enqueue_panel("bankrupt", {}, "", func() -> bool: return true)
			elif not mine:
				var f: Variant = Game.sim.farm(e.get("farmId"))
				_toast("📉 Gospodarstwo %s zbankrutowało! Wieś aż huczy od plotek." % (f.name if f is Dictionary else ""), "warn", 6000)
		"gossip":
			var at: Variant = _at("krysia")
			var lines: Array = e.get("lines", [])
			if at != null and lines.size() > 0:
				_fx().call("speech", "🗣️ %s" % lines[0], at, 9000)
		"roosterCrow":
			if mine:
				var v: Node = ui.view
				var hens: Variant = v.call("layer", "hens") if v != null and v.has_method("layer") else null
				var pos: Variant = hens.call("crow", e.get("coopId", "")) if hens != null and hens.has_method("crow") else null
				var at: Variant = _at(pos) if pos != null else null
				if at != null:
					_fx().call("speech", "Kukuryku! 🐓", at, 1800)
		# ---------- etap 4 ----------
		"fieldWorkDone":
			if e.get("farmId") != pid:
				return
			if e.get("failed") != null:
				_toast("⚠️ %s nie wyszła: %s" % [UITexts.ACTION_NAMES.get(e.get("action"), "Praca"), UITexts.error_text(e.failed)], "warn", 3500)
				return
			if e.get("targetFarmId") != pid:
				return
			if e.get("action") == "harvest" or e.get("action") == "mow":
				var sold: String = (" (nie zmieściło się %s – sprzedane od ręki za %s)" % [J.str(e.sold), UITexts.zl(J.nz(e.get("total"), 0.0))]) if J.truthy(e.get("sold")) else ""
				_toast("🧺 %s: %s %s%s" % ["Skoszone" if e.action == "mow" else "Zebrane", UITexts.item_label(d, e.get("item", "")), UITexts.qty_text(e.get("item", ""), float(e.get("qty", 0.0))), sold], "good", 3500, J.truthy(e.get("byHelper")))
		"cropReady":
			if mine:
				var c: Variant = Fields.crop_def(d, e.get("crop"))
				_toast("🌾 Dojrzało: %s! Zbierz w ciągu kilku dni, zanim przejrzeje." % (c.name if c != null else ""), "good", 4000, true)
		"cropLost":
			if mine:
				var c: Variant = Fields.crop_def(d, e.get("crop"))
				_toast("❄️ %s zmarzła – zima przyszła przed zbiorem." % (c.name if c != null else "Uprawa"), "error", 5000)
		"weatherChanged":
			var w: Variant = d.weather.types.get(e.get("weather"))
			if w != null and (["storm", "drought", "frost"].has(e.get("weather")) or J.truthy(e.get("hail"))):
				_toast("%s Dziś: %s%s" % [w.icon, w.name, " – może sypnąć gradem!" if J.truthy(e.get("hail")) else ""], "warn", 4000)
		"weatherDamage":
			if mine:
				var payout := float(J.nz(e.get("payout"), 0.0))
				_toast("%s zniszczył część upraw (%d zag., strata ok. %s)%s." % ["🌨️ Grad" if e.get("kind") == "hail" else "🥶 Przymrozek", e.get("beds", []).size(), UITexts.zl(e.get("lostValue", 0.0)),
					(" – ubezpieczenie wypłaca %s" % UITexts.zl(payout)) if payout > 0.0 else ""], "warn" if payout > 0.0 else "error", 6000)
		"insurancePaid":
			if mine:
				_toast("🛡️ Ubezpieczenie wypłaca %s za suszę." % UITexts.zl(e.get("payout", 0.0)), "good", 4000)
		"tractorBroken":
			if mine:
				_toast("🔧 Ciągnik się zepsuł! Mechanik w miasteczku (okno Miasteczko → Maszyny).", "error", 6000)
		"workBlocked":
			if mine:
				_toast("⛽ %s czeka: brak paliwa do ciągnika. Kup w miasteczku." % UITexts.ACTION_NAMES.get(e.get("action"), "Praca"), "warn", 5000)
		"combineDone":
			if mine:
				_toast("🚜 Kombajn skosił %s zagonów zboża." % J.str(e.get("beds", 0)), "good", 4000)
		"milkCollected":
			if mine:
				_toast("🥛 Wóz ze zlewni zabrał %s l mleka: +%s." % [J.str(e.get("liters", 0)), UITexts.zl(e.get("total", 0.0))], "good", 3000, true)
		"milkSpoiled":
			if mine:
				_toast("🥛 %s l mleka się zepsuło – zbyt długo stało." % J.str(e.get("liters", 0)), "warn", 4000)
		"calfBorn":
			if mine:
				var rare := J.truthy(e.get("rare"))
				_fx().call("confetti", 80 if rare else 30)
				var br: Variant = Livestock.beast_breed(d, e.get("breed"))
				_toast("🐮 %s urodziła cielę%s" % [e.get("motherName", ""), (" – rzadkiej rasy: %s!" % (br.name if br != null else "")) if rare else "!"], "good", 6000)
		"pigletsBorn":
			if mine:
				_toast("🐷 %s ma %s prosiąt!" % [e.get("motherName", ""), J.str(e.get("count", 0))], "good", 5000)
		"beastSick":
			if mine:
				_toast("🤒 %s choruje – wezwij weterynarza (okno budynku)." % e.get("name", ""), "warn", 5000)
		"livestockBought":
			if mine:
				var br: Variant = Livestock.beast_breed(d, e.get("breed"))
				_toast("%s Nowe zwierzę: %s (%s)." % [UITexts.species_icon(J.nz(e.get("species"), e.get("kind"))), e.get("name", ""), br.name if br != null else ""], "good", 3500)
		"livestockSold":
			if mine:
				_toast("💰 Sprzedano: %s%s za %s." % [e.get("name", ""), (" (%s kg)" % J.str(J.round(float(e.weight)))) if J.truthy(e.get("weight")) else "", UITexts.zl(e.get("price", 0.0))], "good", 3500)
		"machineBought":
			if mine:
				var item: String = str(e.get("item", ""))
				var tool: Variant = d.machines.tools.get(item)
				var nm: String = tool.name if tool is Dictionary else (d.machines.tractors.old.name if item == "tractor" else d.machines.tractors.new.name)
				_toast("🚜 Kupiono: %s!" % nm, "good", 4000)
		"leagueOpen":
			if mine:
				_toast("🏆 Gmina szuka Gospodarza Roku! Tabela i zgłoszenia pod przyciskiem 🏆.", "good", 6000)
		"leagueJoined":
			if mine:
				_fx().call("confetti", 40)
				_toast("📝 Zgłoszenie przyjęte. Na razie %d. miejsce. Komisja przyjeżdża w ostatni dzień każdej pory roku." % int(e.place), "good", 6000)
		"leagueReview", "leagueYear":
			if mine:
				ui.enqueue_panel("league_review", {"e": e}, "", func() -> bool: return true)
		"gloryStep":
			if mine:
				var st: Dictionary = J.find(Glory.road_def(d, e.road).steps, func(x: Dictionary) -> bool: return x.id == e.step)
				_toast("🛤️ Krok do potęgi: %s!" % st.text, "good", 5000)
		"gloryWon":
			if mine:
				ui.enqueue_panel("glory_won", {"road": e.road, "all": e.all}, "", func() -> bool: return Glory.of(_player()) != null)
		"managerOpen":
			if mine:
				_toast("🗝️ Możesz zatrudnić zarządcę, który przejmie codzienną robotę. Szukaj przycisku 🗝️.", "good", 6000)
		"managerHired":
			if mine:
				_toast("🗝️ %s zaczyna od zaraz. Kury już stoją na baczność." % Manager.person(d, _player()).name, "good", 4500)
		"managerFired":
			if mine:
				_toast("👋 Zarządca oddał klucze i zjadł pożegnalny rosół. Codzienna robota wraca do ciebie.", "info", 4500)
		"managerUnpaid":
			if mine:
				_toast("🗝️ Zabrakło %s na dniówkę. Zarządca poczeka, aż w kasie coś będzie." % UITexts.zl(e.wage), "warn", 6000)
		"managerReport":
			if mine:
				_toast("🗝️ Raport zarządcy: zarobione %s, wydane %s." % [UITexts.zl(e.report.earned), UITexts.zl(e.report.spent)], "info", 4000, true)
		"agroOpen":
			if mine:
				_toast("🏬 AGROMAX rusza po klientów! Kto gdzie kupuje, zobaczysz pod przyciskiem 🏬.", "warn", 6000)
		"agroTier":
			if mine:
				var at: Dictionary = d.agromax.tiers[int(e.tier)]
				var av: String = d.region.villages[e.village].name
				if not e.up and int(e.tier) == 0:
					_fx().call("confetti", 30)
				_toast("%s %s: %s." % [at.icon, av, str(at.name).to_lower()], "warn" if e.up else "good", 4500, e.up)
		"agroPromo":
			if mine:
				_toast("📰 Gazetka AGROMAX-u: „%s”. Od jutra wsie mniej zapłacą za: %s." % [Agromax.promo_def(d, e.promo).title, UITexts.category_name(d, e.promo.cat)], "warn", 6000)
		"agroPromoEnd":
			if mine:
				_toast("📰 Promocja w AGROMAX-ie skończona. Gazetka poszła na podpałkę.", "info", 3500, true)
		"agroBus":
			if mine:
				_toast("🚌 Za kilka dni darmowy autobus AGROMAX-u jedzie %s. Zdążysz tam przed nim z towarem?" % d.region.villages[e.village].to, "warn", 6000)
		"agroBusEmpty":
			if mine:
				_fx().call("confetti", 40)
				_toast("🎉 %s: autobus odjechał pusty! Ludzie wolą twój towar." % d.region.villages[e.village].name, "good", 5000)
		"agroBusGone":
			if mine:
				_toast("🚌 Autobus zabrał trochę klientów: %s. Wrócą, gdy znów przyjedziesz." % d.region.villages[e.village].name, "info", 4500)
		"agroTasted":
			if mine:
				_toast("🥄 %s: półmiski puste, ludzie wracają do swoich.%s" % [d.region.villages[e.village].name, " Krysia dopilnowała." if e.auto else ""], "good", 3500, e.auto)
		"agroPosted":
			if mine:
				_toast("📌 %s: plakaty wiszą. Jeden krzywo, ale to celowo." % d.region.villages[e.village].name, "good", 3500)
		"agroFest":
			if mine:
				_fx().call("confetti", 120)
				_toast("🎪 Festyn Pięciu Wsi! Orkiestra gra, kalosz leci, AGROMAX świeci pustkami.", "good", 6000)
		"batchReady":
			if mine:
				var wb: Variant = Livestock.find_building(_player(), e.buildingId)
				var made: String = d.processing.recipes[e.recipe].out.keys()[0]
				_toast("%s %s: %s gotowe do odbioru." % [_item_icon(made), d.buildings[wb.type].name if wb != null else "Warsztat", _item_name(made).to_lower()], "good", 3500, true)
		"batchCollected":
			if mine and not J.truthy(e.get("byMachine")):
				var got: Array = e.got.keys().map(func(i: String) -> String: return "%s %s %s" % [_item_icon(i), _item_name(i).to_lower(), UITexts.qty_text(i, e.got[i])])
				_toast("🧺 Odebrane: %s.%s" % [", ".join(got), " Następna porcja już się robi." if float(e.again) > 0.0 else ""], "good", 3000)
		"feedMilled":
			if mine:
				_toast("⚙️ Śrutownik zrobił %s worków paszy." % J.str(e.get("bags", 0)), "good", 2500)
		"buildingUpgraded":
			if mine:
				_toast("🔨 %s rozbudowana!" % d.buildings.get(e.get("kind"), {}).get("name", "Budynek"), "good", 3000)
		"fieldLaidOut":
			if mine:
				_toast("📐 Wytyczono %d zagonów. Zaoraj je i obsiej (okno Pole)." % e.get("beds", []).size(), "good", 4000)
		"helperQuit":
			if mine:
				_toast("😠 %s rzuca robotę%s! Za niska dniówka." % [e.get("name", ""), (" i idzie do: %s" % _owner(e.toFarmId)) if e.get("toFarmId") != null else ""], "error", 6000)
		"orderDelivery":
			if mine:
				_toast("🥛 Dostawa dla: %s (%s/%s) +%s" % [e.get("client", ""), J.str(e.get("delivered", 0)), J.str(e.get("of", 0)), UITexts.zl(e.get("total", 0.0))], "good", 2500, true)
		"marketOpened":
			if float(_player().get("level", 1)) >= 2.0:
				_toast("🎪 Festynowy targ otwarty!" if J.truthy(e.get("festival")) else "🧺 Targ otwarty! Kliknij plac przy kościele, żeby wystawić jajka.", "info", 3500)
			if Game.skip.get("kind") == "market":
				Game.stop_skip("")
		# ---------- etap 5: scenariusze ----------
		"scenarioEnded":
			if mine:
				ui.on_scenario_ended(e)
		"debtInstallment":
			if mine:
				var left := float(e.get("left", 0.0))
				_toast("🏦 Bank pobrał ratę: %s. %s" % [UITexts.zl(e.get("amount", 0.0)), ("Do spłaty zostało %s." % UITexts.zl(left)) if left > 0.0 else "Dług spłacony!"], "info", 5000)


func _find_hen(id: Variant) -> Variant:
	for a in _player().animals:
		if a.id == id:
			return a
	return null


# ---------- etap 5: gałęzie (branchWorld.js → branchEvent) ----------

func branch_event(e: Dictionary) -> void:
	if e.get("farmId") != _pid():
		return
	var d := _d()
	var n := func(v: Variant) -> float: return float(J.nz(v, 0.0))
	match str(e.get("type", "")):
		"swarm":
			ui.attention("rój uciekł z ula!")
			_toast("🐝 Rój wyleciał z ula i siadł na drzewie! Stuknij go albo złap w oknie pasieki, zanim odleci.", "warn", 7000)
		"swarmLost":
			_toast("🐝 Rój odleciał do lasu. Następnym razem przeglądaj ule częściej wiosną.", "warn", 5000)
		"beesSick":
			_toast("🤒 Pszczoły w jednym z uli chorują – lecz je w oknie pasieki.", "warn", 5000)
		"beesHungry":
			_toast("🍯 Pszczołom kończą się zapasy – dokarm syropem.", "warn", 5000)
		"beesMice":
			_toast("🐭 Mysz w ulu! Zwężony wylotek by ją zatrzymał.", "warn", 4500)
		"beeWaterEmpty":
			_toast("💧 Poidło dla pszczół jest puste – dolej wody (okno pasieki).", "warn", 4500)
		"colonyDied":
			ui.attention("rodzina pszczela zginęła")
			_toast("🥶 Jedna rodzina pszczela nie przetrwała zimy. Jesienią dokarmiaj słabe ule." if e.get("reason") == "winter" else "🐝 Słaba rodzina pszczela wymarła.", "error", 6000)
		"beesWintered":
			var h: float = n.call(e.get("hives"))
			_toast("🌸 Wiosna! Przezimowało %s %s pszczół." % [J.str(h), "rodzina" if h == 1.0 else "rodzin"], "good", 5000)
		"hiveInspected":
			_toast("🔍 Przegląd ula: miodu ok. %s kg, siła %s%%%s%s." % [J.str(e.get("honeyKg", 0)), J.str(J.round(n.call(e.get("strength")) * 100.0)),
				", chore pszczoły!" if J.truthy(e.get("sick")) else "", ", silna rodzina – może się wyroić" if J.truthy(e.get("swarmRisk")) else ""], "warn" if J.truthy(e.get("sick")) else "info", 4500)
		"colonyBought":
			_toast("🐝 Nowa rodzina pszczela w ulu (%s)." % UITexts.zl(e.get("price", 0.0)), "good", 3500)
		"queenReplaced":
			var q: Variant = d.breeds.get("queens", {}).get(str(e.get("breed")))
			_toast("👑 Nowa matka w ulu: %s%s." % [q.name if q is Dictionary else str(e.get("breed")), " – nowość w Księdze!" if J.truthy(e.get("isNew")) else ""], "good", 4000)
		"beesTreated":
			var c: float = n.call(e.get("count"))
			_toast("💉 Wyleczono %s %s (%s)." % [J.str(c), "ul" if c == 1.0 else "ule", UITexts.zl(e.get("price", 0.0))], "good", 3000)
		"beesFed":
			var p: float = n.call(e.get("portions"))
			_toast("🧴 Dokarmiono pszczoły: %s %s syropu." % [J.str(p), "porcja" if p == 1.0 else "porcje"], "good", 2500)
		"kitsBorn":
			_toast("🐇 %s ma %s młodych!%s" % [e.get("motherName", ""), J.str(e.get("count", 0)), " Jedno ma rzadkie umaszczenie!" if J.truthy(e.get("rare")) else ""], "good", 5000)
			if J.truthy(e.get("isNew")):
				_toast("📖 Nowa rasa królika w Księdze!", "good", 4000)
		"rabbitDied":
			var why: String = {"hunger": "z głodu – pilnuj siana", "age": "ze starości", "disease": "choroba"}.get(e.get("reason"), str(e.get("reason", "")))
			_toast("😢 %s nie żyje (%s)." % [e.get("name", ""), why], "warn", 5000)
		"rabbitBought":
			_toast("🐇 Nowy królik: %s (%s)." % [e.get("name", ""), UITexts.zl(e.get("price", 0.0))], "good", 3000)
		"rabbitsSold":
			var q: float = n.call(e.get("qty"))
			_toast("💰 Sprzedano %s %s za %s." % [J.str(q), "królika" if q == 1.0 else "króliki", UITexts.zl(e.get("total", 0.0))], "good", 3500)
		"rabbitCaught":
			_toast("🐇 %s wrócił do klatki." % (e.name if e.get("name") != null else "Królik"), "good", 3000)
		"scrapsReady":
			var b: float = n.call(e.get("buckets"))
			_toast("🪣 Sąsiedzi wystawili resztki dla świnki: %s %s. Stuknij wiadra przy płotach albo zagrodę świnki." % [J.str(b), "wiadro" if b == 1.0 else "wiadra"], "info", 5000)
		"scrapsGone":
			if n.call(e.get("buckets")) > 0.0:
				_toast("🪣 Resztki od sąsiadów się zmarnowały – nikt ich nie odebrał.", "warn", 4000)
		"standSale":
			_toast("🧺 Przechodzień kupił na stoisku: %s ×%s (%s)." % [UITexts.item_label(d, str(e.get("item", ""))), J.str(e.get("qty", 0)), UITexts.zl(e.get("total", 0.0))], "good", 2500)
		"slugs":
			_toast("🐌 Po deszczu ślimaki zjadły część grządek (%d). Granulat chroni przez kilka dni." % e.get("beds", []).size(), "warn", 5000)
		"fruitRipe":
			var k: Variant = Orchard.tree_kind(d, e.get("kind"))
			_toast("%s Owoce dojrzały – zbierz je w sadzie, zanim spadną!" % (k.icon if k is Dictionary else "🍎"), "info", 4500)
		# ---- etap 5.1: pojemność, rozród, tymczasowy kojec ----
		"breedingPaused":
			var b: Variant = Livestock.find_building(_player(), e.get("buildingId"))
			var kind: Variant = b.type if b != null else e.get("kind")
			_toast("🚫 %s pełna – rozród wstrzymany. Sprzedaj młode, rozbuduj albo dostaw budynek." % d.buildings.get(kind, {}).get("name", "Zagroda"), "warn", 6000)
		"youngNoRoom":
			var lost: float = n.call(e.get("lost"))
			if e.get("species") == "hen":
				_toast("🐣 Kurnik pełny – %s %s. Zrób miejsce przed wylęgiem." % [J.str(lost), "jajko się nie wykluło" if lost == 1.0 else "jajek się nie wykluło"], "warn", 5000)
			else:
				_toast("🍼 %s urodziła mniej młodych – zabrakło miejsca (%s)." % [e.motherName if e.get("motherName") != null else "Samica", J.str(lost)], "warn", 5000)
		"placeCrowded":
			var b: Variant = Livestock.find_building(_player(), e.get("placeId"))
			var nm: String = d.buildings.get(b.type, {}).get("name", "budynek") if b != null else "budynek"
			_toast("😣 Ciasno: %s – %s%s/%s miejsc. Zwierzęta częściej chorują, wkrótce zabraknie miejsca na młode." % [nm, J.str(e.get("used", 0)),
				(" (+%s w drodze)" % J.str(e.reserved)) if J.truthy(e.get("reserved")) else "", J.str(e.get("capacity", 0))], "warn", 6000)
		"holdingPen":
			ui.attention("zwierzęta bez miejsca")
			var c: float = n.call(e.get("count"))
			_toast("🚧 %s %s w budynkach – czekają w tymczasowym kojcu u sąsiada (przycisk 🚧)." % [J.str(c), "zwierzę nie zmieściło się" if c == 1.0 else "zwierząt nie zmieściło się"], "warn", 6000)
		"holdingSold":
			var c: float = n.call(e.get("count"))
			_toast("💰 Skup kupił %s %s z kojca za %s." % [J.str(c), "zwierzę" if c == 1.0 else "zwierząt", UITexts.zl(e.get("total", 0.0))], "good", 3000)
		"holdingPlaced":
			_toast("🏠 Zwierzę wróciło z kojca do budynku.", "good", 2500)
		"breedingSet":
			_toast("💕 Para połączona – młode będą się pojawiać, gdy jest miejsce." if J.truthy(e.get("on")) else "🚧 Samiec oddzielony – żadnych nowych ciąż, dopóki nie połączysz pary.", "info", 3500)
		# etap 5.1: automatyka, obchód, raport pomocnika
		"deviceBought":
			var dv: Variant = d.automation.devices.get(str(e.get("device")))
			_toast("%s %s zamontowane – mniej codziennej roboty." % [dv.get("icon", "⚙️") if dv is Dictionary else "⚙️", dv.name if dv is Dictionary else "Urządzenie"], "good", 3000)
		"helperReport":
			var missed: Array = e.get("missed", []) if e.get("missed") is Array else []
			if missed.is_empty():
				return
			var H: Dictionary = d.balance.helper
			var why: Array = []
			for m in missed:
				var r: String = H.missedReasons.get(m.get("reason"), str(m.get("reason")))
				if not why.has(r):
					why.append(r)
			_toast("📋 %s wczoraj nie zdążył ze wszystkim (%d× – %s). Zajrzyj do okna pomocników." % [e.get("name", ""), missed.size(), ", ".join(why)], "warn", 6000)
		"helperRefused":
			var reason: Variant = e.get("reason")
			_toast("🙅 %s nie chce pracować przy ulach: %s" % [e.get("name", ""), UITexts.ERRORS.get(reason, "tego nie zrobię")], "info", 4000)
