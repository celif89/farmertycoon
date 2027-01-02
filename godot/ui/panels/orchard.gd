extends UIPanel
## Okno sadu (src/ui/panels/orchard.js, etap 5): drzewa owocowe, lipy i akacje gracza – wiek, kwitnienie, owoce,
## dojrzewanie, przymrozek, zbiór, przycinanie i sadzenie nowych drzewek (miejsce wybiera się samo: obok sadu
## albo w wolnym kącie działki).
## args: {treeId: drzewo do pokazania na górze listy}

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")
const ObjectTools := preload("res://ui/object_tools.gd")

var head: Label
var list: VBoxContainer
var actions: VBoxContainer
var plant: VBoxContainer


func title() -> String:
	return "🍎 Sad"


func kind() -> String:
	return "orchard"


func width() -> float:
	return 540.0


func build(b: VBoxContainer) -> void:
	var top := P3.card(b, "")
	head = UIKit.para("", "Note")
	top.add_child(head)
	list = P3.stack(section("🌳 Twoje drzewa"), 6)
	actions = section("Prace w sadzie")
	plant = section("🌱 Posadź drzewko")
	plant.add_theme_constant_override("separation", 6)


## Wolne miejsce na drzewko: najpierw obok istniejących drzew (sad rośnie w jednym miejscu), potem dowolne.
static func find_tree_spot(st: Dictionary, d: Dictionary, farm: Dictionary) -> Variant:
	var step := 3.0
	var plots: Array = Land.farm_plots(st, farm)
	for t in farm.get("trees", []):
		if not plots.has(t.plotId):
			continue
		for o in [[step, 0.0], [-step, 0.0], [0.0, step], [0.0, -step], [step, step], [-step, step], [step, -step], [-step, -step]]:
			var x := float(t.x) + float(o[0])
			var z := float(t.z) + float(o[1])
			if J.truthy(Land.can_place(st, d, farm, {"plotId": t.plotId, "x": x, "z": z, "kind": "tree"}).get("ok")):
				return {"plotId": t.plotId, "x": x, "z": z}
	var s: Variant = Land.find_free_spot(st, d, farm, 1.0, "tree")
	return {"plotId": s.plotId, "x": s.x, "z": s.z} if s != null else null


func _tree_status(d: Dictionary, farm: Dictionary, t: Dictionary, season: String, year: float) -> String:
	var K: Variant = Orchard.tree_kind(d, t.kind)
	if K == null:
		return ""
	var yields := J.truthy(K.get("yieldKg"))
	if float(t.age) < float(K.matureDays):
		return "🌱 młode drzewko – %s za ok. %s dni" % ["owocuje" if yields else "kwitnie", J.str(ceilf(float(K.matureDays) - float(t.age)))]
	var bits: Array = []
	if J.truthy(Orchard.is_blooming(d, t, season)):
		bits.append("🌸 kwitnie%s" % ("" if yields else " – pszczoły zbierają nektar"))
	if yields:
		var fruit := float(J.nz(t.get("fruit"), 0.0))
		if J.truthy(Orchard.is_ripe(t)):
			bits.append("🧺 dojrzałe: ok. %s – zbierz, zanim spadną!" % UITexts.kg(fruit))
		elif fruit > 0.0:
			bits.append("🍏 dojrzewa %s%% (ok. %s)" % [J.str(J.round(float(J.nz(t.get("ripe"), 0.0)) * 100.0)), UITexts.kg(fruit)])
		elif J.truthy(t.get("picked")):
			bits.append("✔ zebrane w tym roku")
		else:
			bits.append("czeka na owoce (%s), ok. %s" % [str(UITexts.season_of(d, K.ripenFrom).name).to_lower(), UITexts.kg(float(Orchard.tree_potential(d, farm, t, year)))])
		if float(J.nz(t.get("frost"), 0.0)) > 0.0:
			bits.append("🥶 przymrozek zniszczył %s%% kwiatów" % J.str(J.round(float(t.frost) * 100.0)))
		bits.append("✂️ przycięte" if J.eq(t.get("pruned"), year) else "nie przycięte")
	return " · ".join(bits)


func _pick(tree_ids: Variant) -> void:
	var r := dispatch({"type": "pickFruit", "treeIds": tree_ids})
	if r.get("ok", false):
		var parts: Array = []
		var items: Dictionary = r.events[0].get("items", {})
		for item in items:
			parts.append("%s %s kg" % [UITexts.item_label(data, item), J.str(items[item])])
		toast("🧺 Zebrano: %s." % (", ".join(parts) if not parts.is_empty() else "trochę owoców"), "good", 3500)


func refresh() -> void:
	var farm := player
	var st := state
	var d := data
	var cal := GameTime.calendar_of(float(st.time.minute), d)
	var season: String = cal.season.id
	var year := float(cal.year)
	var trees: Array = farm.get("trees", [])
	if not changed("all", [trees, floorf(float(farm.cash)), cal.day, season, farm.get("pollination"), farm.get("development")]):
		return
	var O: Dictionary = d.orchard
	var poll := float(J.nz(farm.get("pollination"), 0.0))
	UIKit.set_text(head, "%s %s. %s%s" % [cal.season.icon, cal.season.name,
		"Pora przycinania – przycięte drzewo da w tym roku więcej owoców. " if season == "winter" or season == "spring" else "",
		("🐝 Pszczoły zapylają sad: +%s%% owoców." % J.str(J.round(float(d.bees.pollinationBonus) * poll * 100.0))) if poll > 0.0 else "Ule w pobliżu podniosą plony (zapylanie)."])
	var prune_season: bool = O.pruneSeasons.has(season)

	# ---- lista drzew ----
	var focus_id: Variant = args.get("treeId")
	var sorted := trees.duplicate()
	var rank := func(t: Dictionary) -> int: return (2 if t.id == focus_id else 0) + (1 if J.truthy(Orchard.is_ripe(t)) else 0)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) > rank.call(b))
	var items: Array = []
	if sorted.is_empty():
		items.append(["none", "", func() -> Control: return UIKit.para("Nie masz jeszcze drzew. Posadź pierwsze niżej (wiosną albo jesienią).", "Note")])
	for t in sorted:
		var status := _tree_status(d, farm, t, season, year)
		items.append([t.id, [status, J.eq(t.get("pruned"), year), prune_season], _tree_row.bind(d, t, status, year, prune_season, t.id == focus_id)])
	row_list("trees", list, items)
	part("actions", actions, [trees.map(func(t: Dictionary) -> Array: return [J.truthy(Orchard.is_ripe(t)), t.get("pruned")]), year, prune_season], _render_actions.bind(d, trees, year, prune_season))
	var prices: Array = []
	for k in O.kinds:
		prices.append([float(farm.cash) >= float(O.kinds[k].sapling), Progression.is_unlocked(d, farm, O.kinds[k].get("unlock"))])
	part("plant", plant, [season, prices], _render_plant.bind(d, farm, season))


func _tree_row(d: Dictionary, t: Dictionary, status: String, year: float, prune_season: bool, focus: bool) -> Control:
	var K: Variant = Orchard.tree_kind(d, t.kind)
	var yields: bool = K != null and J.truthy(K.get("yieldKg"))
	var ripe := J.truthy(Orchard.is_ripe(t))
	var parts := P3.upgrade_row(null, "focus" if focus else ("gold" if ripe else ""))
	var text: VBoxContainer = parts[0]
	var right: VBoxContainer = parts[1]
	var nm := UIKit.label("%s %s%s" % [K.icon if K != null else "🌳", K.name if K != null else t.kind, " (stare drzewo)" if J.truthy(t.get("old")) else ""], "Bold")
	text.add_child(nm)
	if status != "":
		text.add_child(UIKit.para(status, "Note"))
	if yields and float(J.nz(t.get("fruit"), 0.0)) > 0.0 and not ripe:
		P3.bar(text, "dojrzewanie", float(J.nz(t.get("ripe"), 0.0)), "", 90.0)
	var tid: String = t.id
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	right.add_child(row)
	if yields:
		var pk := button("🧺 Zbierz", func() -> void: _pick([tid]), "primary small")
		UIKit.gate(pk, [Why.when(not ripe, "Owoce jeszcze nie dojrzały.")])
		row.add_child(pk)
		var pr := UIKit.action("✂️ Przytnij", {"type": "pruneTrees", "treeIds": [tid]}, "small")
		UIKit.gate(pr, ["To drzewo jest już w tym roku przycięte."] if J.eq(t.get("pruned"), year) else [Why.when(not prune_season, "Drzewa przycina się zimą i wiosną.")])
		row.add_child(pr)
	row.add_child(P3.look_button(ui, tid, 16.0))
	for bt in ObjectTools.buttons(ui, tid, "tiny", true):
		row.add_child(bt)
	return parts[2]


func _render_actions(d: Dictionary, trees: Array, year: float, prune_season: bool) -> void:
	var O: Dictionary = d.orchard
	P3.wipe(actions)
	var ripe_n := trees.filter(func(t: Dictionary) -> bool: return J.truthy(Orchard.is_ripe(t))).size()
	var prunable := trees.filter(func(t: Dictionary) -> bool:
		var K2: Variant = Orchard.tree_kind(d, t.kind)
		return K2 != null and J.truthy(K2.get("yieldKg")) and not J.eq(t.get("pruned"), year)).size()
	var ar := buttons(actions)
	var pa := button("🧺 Zbierz wszystkie dojrzałe (%d)" % ripe_n, func() -> void: _pick(null), "primary")
	UIKit.gate(pa, [Why.when(ripe_n == 0, "Nie ma teraz dojrzałych owoców.")])
	ar.add_child(pa)
	var pall := button("✂️ Przytnij wszystkie (%d)" % prunable, func() -> void:
		var r := dispatch({"type": "pruneTrees"})
		if r.get("ok", false):
			toast("✂️ Przycięto %s drzew – w tym roku będzie więcej owoców." % J.str(r.events[0].get("count", 0.0)), "good"))
	UIKit.gate(pall, ["Drzewa przycina się zimą i wiosną."] if not prune_season else [Why.when(prunable == 0, "Wszystkie drzewa są już w tym roku przycięte.")])
	ar.add_child(pall)
	note(actions, "Przycinanie: zimą i wiosną (+%s%% plonu). Przejrzałe owoce spadają po ok. %s dniach." % [J.str(J.round(float(O.pruneBonus) * 100.0)), J.str(O.overripeDays)])


func _render_plant(d: Dictionary, farm: Dictionary, season: String) -> void:
	var O: Dictionary = d.orchard
	P3.wipe(plant)
	var can_season := season == "spring" or season == "autumn"
	note(plant, "Drzewko stanie obok twojego sadu (albo w wolnym miejscu na działce)." if can_season else "Drzewa sadzi się wiosną albo jesienią.", "Note" if can_season else "NoteWarn")
	for k in O.kinds:
		var K: Dictionary = O.kinds[k]
		var ok := Progression.is_unlocked(d, farm, K.get("unlock"))
		var parts := P3.upgrade_row(plant, "" if ok else "locked")
		var text: VBoxContainer = parts[0]
		text.add_child(UIKit.label("%s %s" % [K.icon, K.name], "Bold"))
		var what: String
		if J.truthy(K.get("yieldKg")):
			what = "%s – do %s kg z drzewa, owocuje po %s dniach" % [UITexts.item_label(d, K.item), J.str(K.yieldKg), J.str(K.matureDays)]
		else:
			what = "kwitnie %s – miód %s dla pszczół" % [str(UITexts.season_of(d, K.bloom).name).to_lower(), "lipowy" if K.bloom == "summer" else "akacjowy"]
		text.add_child(UIKit.para(what, "Note"))
		if not ok:
			text.add_child(UIKit.lock_for(d, K.get("unlock")))
		var kd: String = k
		var bt := button("🌱 Posadź (%s)" % UITexts.zl(K.sapling), func() -> void:
			var spot: Variant = find_tree_spot(Game.sim.state, data, player)
			if spot == null:
				toast("⚠️ Brak wolnego miejsca na drzewo na twoich działkach.", "error")
				return
			var cmd := {"type": "plantTree", "kind": kd}
			cmd.merge(spot)
			var r := dispatch(cmd)
			if r.get("ok", false):
				toast("🌱 Posadzono: %s. Owocuje za ok. %s dni." % [K.name, J.str(K.matureDays)], "good"), "primary small")
		UIKit.gate(bt, [Why.unlock(d, farm, K.get("unlock")), Why.when(not can_season, "Drzewka sadzi się wiosną albo jesienią."), Why.cash(farm, K.sapling)])
		(parts[1] as Control).add_child(bt)
