extends RefCounted
## „📍 Przestaw” i „🗑️ Usuń” dla wszystkiego, co gracz postawił (kurnik, budynek, ul, grządka, zagon, drzewo).
## Pasek z tymi przyciskami jest na dole okna każdego obiektu (UIPanel.object_id → WindowFrame), a lista wszystkich
## rzeczy – w Budowie (zakładka „📍 Przestaw i usuń”). Logika: sim/relocate.gd (polecenia moveObject, removeObject).

const Relocate := preload("res://sim/relocate.gd")


static func find(id: Variant) -> Variant:
	if id == null or str(id) == "" or Game.sim == null:
		return null
	return Relocate.find_object(Game.sim.player(), str(id))


## Nazwa i ikona obiektu: ["🐇", "Klatki dla królików"]. null = obiekt właśnie zniknął (rozebrany, inna gra).
static func label_of(found: Variant) -> Array:
	if found == null:
		return ["📦", "Rzecz"]
	var d: Dictionary = Game.data
	var o: Dictionary = found.obj
	match found.group:
		"coop":
			var coops: Array = Game.sim.player().coops
			var nr := ""
			for i in coops.size():
				if is_same(coops[i], o) and coops.size() > 1:
					nr = " %d" % (i + 1)
			return ["🐔", "%s%s" % [SimState.coop_level_def(d, o).name, nr]]
		"building":
			return [str(d.buildings[found.kind].get("icon", "🏠")), str(Livestock.building_def(d, o).name)]
		"tree":
			var k: Variant = Orchard.tree_kind(d, o.kind)
			return [str(k.icon), str(k.name)] if k != null else ["🌳", "Drzewo"]
	var crop: Variant = d.crops.crops.get(o.get("crop")) if o.get("crop") != null else null
	var what := " (%s)" % str(crop.name).to_lower() if crop != null else ""
	return ["🥕", "Grządka" + what] if found.kind == "gardenBed" else ["🌾", "Zagon" + what]


static func move(ui: Node, id: String) -> void:
	# load, nie preload: tryb budowy i okna odwołują się do siebie nawzajem
	load("res://ui/panels/p2_build_mode.gd").enter_move(ui, id)


## Pytanie ze wszystkimi skutkami, potem polecenie. back – co otworzyć po „Nie” (domyślnie nic).
static func remove(ui: Node, id: String, back: Callable = Callable()) -> void:
	var info: Dictionary = Relocate.removal_info(Game.sim.state, Game.data, Game.sim.player(), id)
	if info.has("error"):
		ui.toast("⚠️ " + UITexts.error_text(info.error), "error", 4500)
		return
	var lab := label_of(info.found)
	var tree: bool = info.found.group == "tree"
	var lines: Array = []
	if float(info.refund) > 0.0:
		lines.append("💰 Za materiał z rozbiórki dostaniesz %s." % UITexts.zl(info.refund))
	if int(info.moved) > 0:
		lines.append("🐾 Zwierzęta (%d) przejdą do innego budynku, w którym jest miejsce." % int(info.moved))
	if int(info.held) > 0:
		lines.append("🚧 Zwierzęta bez miejsca (%d) trafią do kojca u sąsiada – sprzedasz je tam albo przeniesiesz, gdy postawisz nowy budynek." % int(info.held))
	if int(info.colonies) > 0:
		lines.append("🐝 Rodziny pszczół bez ula (%d) odkupi pszczelarz za %s." % [int(info.colonies), UITexts.zl(info.colonyPay)])
	if float(info.honey) >= 0.1:
		lines.append("🍯 W ulu jest jeszcze ok. %s miodu – najpierw go wybierz, bo przepadnie." % UITexts.kg(info.honey))
	if int(info.jobs) > 0:
		lines.append("🏺 Gotowe wyroby i składniki z warsztatu wrócą do spiżarni.")
	if info.growing:
		lines.append("🌱 To, co tu rośnie, przepadnie.")
	lines.append("Tego nie da się cofnąć. Jeśli tylko stoi w złym miejscu, wybierz „📍 Przestaw” – to nic nie kosztuje.")
	ui.confirm("%s %s: %s?" % [lab[0], "Wyciąć" if tree else "Usunąć", lab[1]], "\n".join(lines), func() -> void:
		var r: Dictionary = ui.dispatch({"type": "removeObject", "id": id})
		if not r.get("ok", false):
			return
		var got: float = r.events.back().refund
		ui.toast("🗑️ %s: %s.%s" % [lab[1], "wycięte" if tree else "usunięte", " Zwrot: %s." % UITexts.zl(got) if got > 0.0 else ""], "good"),
		"🗑️ Wytnij" if tree else "🗑️ Usuń", "Zostaw", back)


## Dwa przyciski (icons_only – same ikony, do ciasnych wierszy; do paska w oknie i do listy w Budowie). id_source – id albo Callable zwracające id.
static func buttons(ui: Node, id_source: Variant, style: String = "small", icons_only: bool = false) -> Array:
	var get_id := func() -> String: return str(id_source.call()) if id_source is Callable else str(id_source)
	var out := [
		UIKit.button("📍" if icons_only else "📍 Przestaw", func() -> void: move(ui, get_id.call()), style, "Przenieś w inne miejsce – za darmo"),
		UIKit.button("🗑️" if icons_only else "🗑️ Usuń", func() -> void: remove(ui, get_id.call()), style, "Rozbierz – najpierw zobaczysz, co się stanie"),
	]
	if icons_only: # sam znaczek jest wąski – trudno trafić palcem
		for b: Control in out:
			b.custom_minimum_size.x = 38.0
	return out
