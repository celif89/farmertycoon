extends UIPanel
## Budowa (src/ui/panels/build.js): kurniki (rozbudowa, nowy kurnik stawiany na siatce z podglądem), budynki gospodarskie (etap 4),
## „🌱 Zagroda i ogród” (etap 5: grządka, drzewko, klatki, zagroda świnki, ul, pawilon, szklarnia, stoisko) i działki.
## Stawianie budynku = tryb budowy (ui/panels/p2_build_mode.gd): podgląd pod myszą/palcem, R – obrót, Esc – anuluj.
## args: {tab?} – "coops" | "farm" | "branches" | "plots" | "edit" | "workshops".

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")
const ObjectTools := preload("res://ui/object_tools.gd")
const Processing := preload("res://sim/processing.gd")
const BuildMode := preload("res://ui/panels/p2_build_mode.gd")

const FARM_KINDS := ["cowshed", "pigsty", "barn", "granary", "cellar"]
## Etap 5: małe budynki gałęzi (króliki, świnka, pasieka, szklarnia, stoisko).
const BRANCH_KINDS := ["hutch", "pigPen", "hive", "beePavilion", "greenhouse", "roadStand"]

var coop_list: VBoxContainer
var new_info: VBoxContainer
var new_btn: Button
var farm_list: VBoxContainer
var branch_list: VBoxContainer
var workshop_list: VBoxContainer
var plots_list: VBoxContainer
var sale_list: VBoxContainer
var edit_list: VBoxContainer


func title() -> String:
	return "🔨 Budowa"


func kind() -> String:
	return "build"


func width() -> float:
	return 520.0


func build(b: VBoxContainer) -> void:
	var coops_body := VBoxContainer.new()
	coops_body.add_theme_constant_override("separation", 6)
	coop_list = VBoxContainer.new()
	coop_list.add_theme_constant_override("separation", 6)
	coops_body.add_child(coop_list)
	var ns := section("➕ Nowy kurnik", coops_body)
	new_info = VBoxContainer.new()
	ns.add_child(new_info)
	new_btn = button("📐 Postaw nowy kurnik", func() -> void: BuildMode.enter(ui, "coop"), "primary")
	buttons(ns).add_child(new_btn)
	edit_list = _vbox()
	farm_list = _vbox()
	branch_list = _vbox()
	workshop_list = _vbox()
	var plots_body := _vbox()
	plots_list = section("Twoje działki", plots_body)
	sale_list = section("Na sprzedaż", plots_body)
	var tabs: Array = [
		{"id": "coops", "label": "🏚️ Kurniki", "body": coops_body},
		{"id": "farm", "label": "🐄 Gospodarstwo", "body": farm_list},
		{"id": "branches", "label": "🌱 Zagroda i ogród", "body": branch_list},
		{"id": "plots", "label": "🗺️ Działki", "body": plots_body},
		{"id": "edit", "label": "📍 Przestaw i usuń", "body": edit_list},
	]
	if Processing.active(player):
		tabs.insert(2, {"id": "workshops", "label": "🍲 Warsztaty", "body": workshop_list})
	b.add_child(UIKit.tabs(tabs, Callable(), str(args.get("tab", ""))))


func _vbox() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	return v


func refresh() -> void:
	var st := state
	var d := data
	var farm := player
	if farm.is_empty():
		return
	var cs: Array = []
	for c in farm.coops:
		cs.append([c.level, c.get("insulated"), SimState.coop_occupancy(farm, c.id)])
	var auction: Variant = st.land.get("auction")
	var s := var_to_str([cs, floorf(float(farm.cash)), farm.level, st.land.owners, auction.get("plotId") if auction is Dictionary else "",
		# tylko to, co widać w oknie – pasza i woda zmieniają się co minutę i przebudowywały całe okno
		farm.buildings.map(func(b: Dictionary) -> Array: return [b.id, b.type, b.level, b.x, b.z, Capacity.used_places(farm, b)]),
		farm.get("development", {}).get("owned"), (farm.get("beds", []) as Array).size(), (farm.get("trees", []) as Array).size()])
	if shown(edit_list):
		_render_edit(farm)
	part("coops", coop_list, s, _render_coops.bind(d, farm))
	part("farm", farm_list, s, _render_farm.bind(d, farm))
	part("branches", branch_list, s, _render_branches.bind(st, d, farm))
	if Processing.active(farm):
		part("workshops", workshop_list, s, _render_workshops.bind(d, farm))
	part("plots", plots_list, s, _render_plots.bind(st, d, farm))


## Wszystko, co stoi w gospodarstwie: pokaż, przestaw (za darmo), usuń (zwrot części wartości).
func _render_edit(farm: Dictionary) -> void:
	var all: Array = farm.coops + farm.buildings + farm.get("beds", []) + farm.get("trees", [])
	var items: Array = [["top", "", func() -> Control: return UIKit.para("Coś stoi w złym miejscu albo już tego nie chcesz? Przestawienie jest za darmo. Przed usunięciem zobaczysz, co stanie się ze zwierzętami i ile dostaniesz za materiał.", "Note")]]
	for o in all:
		if J.truthy(o.get("cover")):
			continue # grządki szklarni – razem ze szklarnią
		items.append([o.id, [o.get("level"), o.get("crop")], _edit_row.bind(str(o.id))])
	if items.size() == 1:
		items.append(["none", "", func() -> Control: return UIKit.para("Na razie nic tu nie stoi.", "Note")])
	row_list("edit", edit_list, items)


func _edit_row(oid: String) -> Control:
	var lab := ObjectTools.label_of(ObjectTools.find(oid))
	var right := UIKit.row(null, 4)
	right.add_child(button("👀", func() -> void: C.focus(ui, oid, 22.0), "small", "Pokaż na mapie"))
	for bt in ObjectTools.buttons(ui, oid):
		right.add_child(bt)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	return C.row_card(null, lab[1], "", [right], [], lab[0])


func _render_coops(d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(coop_list)
	var cash := float(farm.cash)
	var i := 0
	for c in farm.coops:
		i += 1
		var lvl: Dictionary = SimState.coop_level_def(d, c)
		var levels: Array = d.buildings.coop.levels
		var next: Variant = levels[int(c.level)] if int(c.level) < levels.size() else null
		var price: float = float(Economy.build_price(d, farm, next.cost)) if next != null else 0.0
		var ok: bool = next != null and Progression.is_unlocked(d, farm, next.get("unlock"))
		var up := action("Rozbuduj (%s)" % UITexts.zl(price) if next != null else "Maks. poziom", {"type": "upgradeCoop", "coopId": c.id}, "primary small")
		UIKit.gate(up, ["To już największy kurnik."] if next == null else [Why.unlock(d, farm, next.get("unlock")), Why.cash(farm, price)])
		var cid: String = c.id
		var show := button("👀 Pokaż", func() -> void: C.focus(ui, cid, 22.0), "small")
		var extras: Array = []
		if next != null and not ok:
			extras.append(UIKit.lock_for(d, next.get("unlock")))
		C.row_card(coop_list, "Kurnik %d: %s" % [i, lvl.name], "%s/%s kur%s" % [J.str(SimState.coop_occupancy(farm, c.id)), J.str(lvl.capacity), " · ocieplony" if J.truthy(c.get("insulated")) else ""],
			[up, show], extras, "🏚️")
	var price := float(Economy.build_price(d, farm, d.buildings.coop.buildCost))
	var ok := Progression.is_unlocked(d, farm, d.buildings.coop.get("unlock"))
	UIKit.clear(new_info)
	note(new_info, "Mały kurnik: %s. Wybierasz miejsce na swojej działce – zielony podgląd = można stawiać, R obraca, Esc anuluje." % UITexts.zl(price))
	if not ok:
		new_info.add_child(UIKit.lock_for(d, d.buildings.coop.get("unlock")))
	UIKit.gate(new_btn, [Why.unlock(d, farm, d.buildings.coop.get("unlock")), Why.cash(farm, price)])


## Etap 4: obora, chlewik, stodoła, spichlerz, piwniczka – stawiane na siatce jak kurnik.
func _render_farm(d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(farm_list)
	note(farm_list, "Budynki stawiasz na swojej działce (podgląd: zielony = można, R – obrót, Esc – anuluj). Obora i chlewik mają przy sobie wybieg.")
	for k in FARM_KINDS:
		var kd: String = k
		var def: Dictionary = d.buildings[kd]
		var lvl: Dictionary = def.levels[0]
		var price := float(Economy.build_price(d, farm, lvl.cost))
		var ok := Progression.is_unlocked(d, farm, lvl.get("unlock"))
		var own: Array = (farm.buildings as Array).filter(func(x: Dictionary) -> bool: return x.type == kd)
		var bt := button("📐 Postaw (%s)" % UITexts.zl(price), func() -> void: BuildMode.enter(ui, kd), "primary small")
		UIKit.gate(bt, [Why.unlock(d, farm, lvl.get("unlock")), Why.cash(farm, price)])
		var right: Array = [bt]
		for x in own:
			var xid: String = x.id
			right.append(button("Otwórz", func() -> void: ui.open_panel("building", {"id": xid}), "tiny"))
		var what := ("%s miejsc" % J.str(lvl.capacity)) if kd == "cowshed" or kd == "pigsty" else ("pojemność %s" % J.str(lvl.capacity))
		var extras: Array = []
		if not ok:
			extras.append(UIKit.lock_for(d, lvl.get("unlock")))
		C.row_card(farm_list, str(def.name), "%s: %s%s" % [lvl.name, what, (" · masz: %d" % own.size()) if own.size() > 0 else ""], right, extras, str(def.get("icon", "🏠")), "Inset", kd)


## Etap 7.1: kuchnia przetworów, piekarnia, serowarnia – co robią i ile kosztują.
func _render_workshops(d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(workshop_list)
	note(workshop_list, "W warsztacie zrobisz z plonów własne wyroby. Są warte więcej niż składniki, nie psują się i kupują je wszystkie wsie.")
	for k in d.processing.buildings:
		var kd: String = k
		var def: Dictionary = d.buildings[kd]
		var lvl: Dictionary = def.levels[0]
		var price := float(Economy.build_price(d, farm, lvl.cost))
		var unlock: Variant = J.nz(lvl.get("unlock"), def.get("unlock"))
		var ok := Progression.is_unlocked(d, farm, unlock)
		var bt := button("📐 Postaw (%s)" % UITexts.zl(price), func() -> void: BuildMode.enter(ui, kd), "primary small")
		UIKit.gate(bt, [Why.unlock(d, farm, unlock), Why.cash(farm, price)])
		var right: Array = [bt]
		for x in farm.buildings.filter(func(y: Dictionary) -> bool: return y.type == kd):
			var xid: String = x.id
			right.append(button("Otwórz", func() -> void: ui.open_panel("workshop", {"id": xid}), "tiny"))
		var goods: Array = Processing.recipes_for(d, kd).map(func(r: String) -> String: return str(d.items[Processing.output_of(d, r)].name).to_lower())
		C.row_card(workshop_list, str(def.name), "%s Przepisy: %s." % [def.desc, ", ".join(goods)], right, [] if ok else [UIKit.lock_for(d, unlock)], str(def.icon), "Inset", kd)


static func _branch_note(kind_id: String, l: Dictionary, def: Dictionary) -> String:
	match kind_id:
		"hutch":
			return "%s królików" % J.str(l.capacity)
		"pigPen":
			return "%s świnki na resztkach od sąsiadów" % J.str(l.capacity)
		"hive":
			return "jeden ul (rodzinę pszczół kupisz w oknie pasieki)"
		"beePavilion":
			return "%s rodzin pod jednym dachem, cieplej zimą" % J.str(def.colonies)
		"greenhouse":
			return "%d grządki pod folią – sieje się o każdej porze" % (l.get("beds", []) as Array).size()
		"roadStand":
			return "%s miejsca na ladzie – przechodnie kupują sami" % J.str(l.get("slots", 0.0))
	return ""


## Etap 5: grządka, drzewko i małe budynki gałęzi. Zamknięte zebrane w jednej linijce.
func _render_branches(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(branch_list)
	note(branch_list, "Ogródek, króliki, świnka, pasieka i stoisko. Nowe rzeczy odblokowujesz w Rozwoju 🌳.")
	var locked: Array = []
	var cash := float(farm.cash)
	# grządka w ogródku – miejsce wybiera się samo (przy domu albo na działce)
	var G: Dictionary = d.crops.garden
	if Progression.is_unlocked(d, farm, "garden"):
		var count := float(FarmCommands.garden_bed_count(farm))
		var limit := float(FarmCommands.garden_bed_limit(d, farm))
		var bt := button("➕ Wytycz (%s)" % UITexts.zl(G.markCost), _add_bed, "primary small")
		UIKit.gate(bt, [Why.when(count >= limit, "Masz już tyle grządek, ile się zmieści. Więcej daje szczebel „Szklarnia foliowa” w Rozwoju (🌳)."), Why.cash(farm, G.markCost)])
		C.row_card(branch_list, "Grządka", "%s×%s m przy domu · masz %s/%s" % [J.str(G.size), J.str(G.size), J.str(count), J.str(limit)],
			[bt, button("Ogródek", func() -> void: ui.open_panel("garden"), "tiny")], [], "🥕", "Inset", "gardenBed")
	else:
		locked.append(["🥕", "Grządka", "garden", "gardenBed"])
	# drzewka – sadzi się w oknie sadu (wiosną i jesienią)
	if Progression.is_unlocked(d, farm, "orchard"):
		var prices: Array = []
		for k in J.values(d.orchard.kinds):
			prices.append(float(k.sapling))
		C.row_card(branch_list, "Drzewko", "od %s · sadzi się wiosną i jesienią · masz drzew: %d" % [UITexts.zl(J.min_of(prices)), (farm.get("trees", []) as Array).size()],
			[button("🌱 Wybierz…", func() -> void: ui.open_panel("orchard"), "primary small")], [], "🌳", "Inset", "tree")
	else:
		locked.append(["🌳", "Drzewko", "orchard", "tree"])
	for k in BRANCH_KINDS:
		var kd: String = k
		var def: Dictionary = d.buildings[kd]
		var lvl: Dictionary = def.levels[0]
		var unlock: Variant = J.nz(lvl.get("unlock"), def.get("unlock"))
		if not Progression.is_unlocked(d, farm, unlock):
			locked.append([str(def.icon), str(def.name), unlock, kd])
			continue
		var price := float(Economy.build_price(d, farm, lvl.cost))
		var own: Array = (farm.buildings as Array).filter(func(x: Dictionary) -> bool: return x.type == kd)
		var bt := button("📐 Postaw (%s)" % UITexts.zl(price), func() -> void: BuildMode.place_building(ui, kd), "primary small")
		UIKit.gate(bt, [Why.cash(farm, price)])
		var right: Array = [bt]
		if J.truthy(def.get("colonies")):
			if own.size() > 0:
				right.append(button("🐝 Pasieka", func() -> void: ui.open_panel("apiary"), "tiny"))
		else:
			for x in own.slice(0, 3):
				var xid: String = x.id
				right.append(button("Otwórz", func() -> void: ui.open_panel("building", {"id": xid}), "tiny"))
		C.row_card(branch_list, str(def.name), "%s%s" % [_branch_note(kd, lvl, def), (" · masz: %d" % own.size()) if own.size() > 0 else ""], right, [], str(def.get("icon", "🏠")), "Inset", kd)
	if not locked.is_empty():
		note(branch_list, "🔒 Jeszcze zamknięte. Stuknij kłódkę, żeby otworzyć Rozwój na tej gałęzi.")
		var grid := UIKit.columns(branch_list, 230.0)
		for x in locked:
			var lk: PanelContainer = C.row_card(grid, x[1], "", [], [UIKit.lock_for(d, x[2])], x[0], "Inset", x[3])
			lk.get_child(0).modulate.a = 0.75
	buttons(branch_list).add_child(button("🌳 Rozwój gospodarstwa", func() -> void: ui.open_panel("development"), "small"))


func _add_bed() -> void:
	var spot: Variant = Land.find_garden_spot(state, data, player)
	if spot == null:
		toast("⚠️ Brak wolnego miejsca na grządkę.", "error")
		return
	var cmd: Dictionary = (spot as Dictionary).duplicate()
	cmd["type"] = "buildBed"
	cmd["garden"] = true
	var r := dispatch(cmd)
	if r.get("ok", false):
		toast("🥕 Nowa grządka wytyczona. Przekop ją i posiej!", "good")


func _render_plots(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(plots_list)
	for id in Land.farm_plots(st, farm):
		var p: Dictionary = Land.plot_def(d, id)
		var pid: String = id
		C.row_card(plots_list, str(p.name), "%s m²%s" % [J.str(J.round(Land.plot_area(d, id))), " · siedlisko" if J.truthy(p.get("home")) else ""],
			[button("👀", func() -> void: C.focus(ui, "plot:" + pid, 50.0), "small", "Pokaż na mapie")], [], "🏡" if J.truthy(p.get("home")) else "🟩")
	UIKit.clear(sale_list)
	if not Progression.is_unlocked(d, farm, "land"):
		var ln := UIKit.lock_for(d, "land")
		sale_list.add_child(ln)
	var sale: Array = Land.plots_for_sale(st, d)
	if sale.is_empty():
		note(sale_list, "Wszystkie działki mają już właścicieli.")
	var auction: Variant = st.land.get("auction")
	for id in sale:
		var p: Dictionary = Land.plot_def(d, id)
		var is_auction: bool = auction is Dictionary and auction.get("plotId") == id
		var pid: String = id
		C.row_card(sale_list, "%s%s" % ["🔨 " if is_auction else "", p.name], "%s m², %s%s – %s" % [J.str(J.round(Land.plot_area(d, id))), p.get("terrain", ""),
			", przy drodze" if J.truthy(p.get("roadside")) else "", "licytacja!" if is_auction else UITexts.zl(Land.plot_price(d, id))],
			[button("Szczegóły", func() -> void: ui.open_panel("plot", {"id": pid}), "small")], [], "🪧")
