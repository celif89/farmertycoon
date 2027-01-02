extends RefCounted
## Wspólne klocki okien pola, ogródka, budynków, miasteczka i budowy (odpowiedniki farmText.js i części barn.js):
## wiersz-karta „.upgrade-row”, wiersz opieki „.care-row”, paski z podpisem, lista rozwijana, sekcja automatyki,
## rozbudowa budynku (upgradeRow), kafelek zagonu. Bez class_name – wczytuj przez preload.

const Why := preload("res://ui/why.gd")
const BedTile := preload("res://ui/panels/p2_bed_tile.gd")
const AUTOMATION := "res://ui/panels/automation_section.gd"

## Gatunek zwierząt budynku (buildings.json → species): obora – cow, chlewik i zagroda świnki – pig, klatki – rabbit.
static func species_of(data: Dictionary, type: Variant) -> String:
	var d: Variant = data.buildings.get(str(type))
	return str(d.get("species", "")) if d is Dictionary and d.get("species") != null else ""


## Klasa paska z JS (meter(v, 'low' | 'water' | 'clean' | 'bad')) → odmiana ProgressBar z motywu.
static func meter_variant(cls: String) -> String:
	match cls:
		"low", "bad":
			return "MeterLow"
		"water":
			return "MeterBlue"
		"clean":
			return "MeterGreen"
	return ""


static func meter(value: float, cls: String = "", height: float = 10.0) -> ProgressBar:
	return UIKit.meter(value, meter_variant(cls), height)


## Karta wiersza (.upgrade-row): po lewej pogrubiony tytuł i notatki, po prawej przyciski (kolumna).
## extras – dodatkowe węzły pod notatką (np. kłódka, pasek). Zwraca kartę (PanelContainer).
static func row_card(parent: Control, title_text: String, note_text: String = "", right: Array = [], extras: Array = [], icon: String = "", variant: String = "Inset", help: String = "") -> PanelContainer:
	var card := UIKit.boxed(parent, variant)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	card.add_child(r)
	if icon != "":
		var ic := UIKit.label(icon)
		ic.add_theme_font_size_override("font_size", 24)
		ic.custom_minimum_size.x = 32
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(ic)
	var txt := VBoxContainer.new()
	txt.add_theme_constant_override("separation", 1)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(txt)
	if title_text != "":
		txt.add_child(UIKit.titled(title_text, help))
	if note_text != "":
		txt.add_child(UIKit.para(note_text, "Note"))
	for x in extras:
		if x is Control:
			if (x as Control).size_flags_horizontal == Control.SIZE_FILL and x is PanelContainer:
				(x as Control).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			txt.add_child(x)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for c in right:
		if c is Control:
			col.add_child(c)
	if col.get_child_count() > 0:
		r.add_child(col)
	else:
		col.free()
	return card


## Wiersz opieki (.care-row): ikona, opis + pasek, przycisk po prawej.
static func care_row(parent: Control, icon: String, text: String, value: float, cls: String = "", btn: Control = null) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ic := UIKit.label(icon)
	ic.add_theme_font_size_override("font_size", 20)
	ic.custom_minimum_size.x = 28
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(ic)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UIKit.para(text, "Small"))
	mid.add_child(meter(value, cls, 9.0))
	r.add_child(mid)
	if btn != null:
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(btn)
	if parent != null:
		parent.add_child(r)
	return r


## Trzy paski obok siebie (💧 wilgoć, 🟫 żyzność, 🌿 chwasty) – .bed-meters.
static func meters_row(parent: Control, list: Array) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in list:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UIKit.label(str(m[0]), "Small"))
		v.add_child(meter(float(m[1]), str(m[2]), 8.0))
		r.add_child(v)
	if parent != null:
		parent.add_child(r)
	return r


## Lista rozwijana (<select>) – trwała między odświeżeniami. items = [[id, tekst], …]. Zwraca OptionButton.
static func select_box(on_pick: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.fit_to_longest_item = false
	ob.clip_text = true
	ob.custom_minimum_size.x = 150
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(func(i: int) -> void:
		if on_pick.is_valid():
			on_pick.call(str(ob.get_item_metadata(i))))
	return ob


## Podmienia pozycje listy tylko, gdy się zmieniły (i gdy lista nie jest rozwinięta). Zwraca wybrane id.
static func set_options(ob: OptionButton, items: Array, current: Variant) -> String:
	var sig := JSON.stringify(items)
	if ob.get_meta("sig", "") != sig and not ob.get_popup().visible:
		ob.set_meta("sig", sig)
		ob.clear()
		for i in items.size():
			ob.add_item(str(items[i][1]))
			ob.set_item_metadata(i, items[i][0])
		# lista ma być tak szeroka, żeby żadna pozycja nie była ucięta (przycisk obok przeskoczy wtedy do nowej linijki)
		var f := ob.get_theme_font("font")
		var widest := 0.0
		for it in items:
			widest = maxf(widest, f.get_string_size(str(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, ob.get_theme_font_size("font_size")).x)
		ob.custom_minimum_size.x = clampf(widest + 46.0, 120.0, 400.0)
	var pick := -1
	for i in ob.item_count:
		if current != null and str(ob.get_item_metadata(i)) == str(current):
			pick = i
	if pick < 0 and ob.item_count > 0:
		pick = 0
	if pick >= 0 and ob.selected != pick:
		ob.select(pick)
	if pick >= 0:
		ob.tooltip_text = ob.get_item_text(pick)
	return str(ob.get_item_metadata(pick)) if pick >= 0 else ""


## Sekcja automatyki (inny autor: automation_section.gd). Brak pliku → null.
static func device_section(panel: UIPanel, parent: Control, place_id: Variant) -> Control:
	if not ResourceLoader.exists(AUTOMATION):
		return null
	var scr: Variant = load(AUTOMATION)
	if scr == null:
		return null
	return (scr as Script).call("build", panel, parent, place_id)


static func refresh_devices(dev: Control) -> void:
	if dev != null and is_instance_valid(dev) and dev.has_method("refresh"):
		dev.call("refresh")


## Kamera na obiekt („👀 Pokaż”): zamyka okno i leci do celu.
static func focus(ui: Node, what: String, dist: float) -> void:
	ui.windows.close()
	if ui.view != null and ui.view.has_method("focus_on"):
		ui.view.call("focus_on", what, dist)


## Rozbudowa budynku (barn.js → upgradeRow) – też dla klatek, zagrody świnki i magazynów.
static func upgrade_row(panel: UIPanel, parent: Control, data: Dictionary, farm: Dictionary, b: Dictionary) -> PanelContainer:
	var def: Dictionary = data.buildings[b.type]
	var cur: Dictionary = Livestock.building_def(data, b)
	var levels: Array = def.levels
	var lvl := int(b.get("level", 1.0))
	var next: Variant = levels[lvl] if lvl < levels.size() else null
	var price: float = float(Economy.build_price(data, farm, next.cost)) if next != null else 0.0
	var ok: bool = next != null and Progression.is_unlocked(data, farm, next.get("unlock"))
	var bid: String = b.id
	var up := UIKit.button("Rozbuduj: %s (%s)" % [next.name, UITexts.zl(price)] if next != null else "Najwyższy poziom",
		func() -> void: panel.dispatch({"type": "upgradeBuilding", "buildingId": bid}), "primary small")
	UIKit.gate(up, ["To już najwyższy poziom."] if next == null else [Why.unlock(data, farm, next.get("unlock")), Why.cash(farm, price)])
	var note_text := ""
	if next != null:
		note_text = "Następny poziom: %d %s, do %s porcji naraz, robota idzie %s× szybciej niż na początku.%s" % [int(next.slots), UITexts.plural(next.slots, "stanowisko", "stanowiska", "stanowisk"), J.str(next.size), J.str(next.speed).replace(".", ","), " Dojdą nowe przepisy." if data.processing.recipes.values().any(func(r: Dictionary) -> bool: return r.workshop == b.type and float(r.level) == float(next.level)) else ""] if J.truthy(def.get("workshop")) else "Następny poziom: %s%s." % [J.str(next.capacity), " miejsc" if species_of(data, b.type) != "" else " jednostek miejsca"]
	var extras: Array = []
	if next != null and not ok:
		extras.append(UIKit.lock_for(data, next.get("unlock")))
	return row_card(parent, "%s (poziom %s)" % [cur.name, J.str(b.get("level", 1.0))], note_text, [up], extras, str(def.get("icon", "🏠")))


## Nazwa domu sąsiada (wylosowana wieś: world.village.houses).
static func house_name(state: Dictionary, house_id: Variant) -> String:
	var w: Variant = state.get("world")
	if w is Dictionary and w.get("village") is Dictionary:
		for h in w.village.get("houses", []):
			if J.eq(h.get("id"), house_id):
				return str(h.get("name", ""))
	return "dom %s" % J.str(house_id)


## Kafelek zagonu/grządki (przycisk rysowany: gleba, roślina rosnąca od dołu, zaznaczenie, gotowe, chwasty, sucho).
static func bed_tile(size: float, on_press: Callable) -> Button:
	var t: Button = BedTile.new()
	t.custom_minimum_size = Vector2(size, size)
	t.pressed.connect(on_press)
	return t


## Tekst „N zagon/zagony/zagonów”.
static func n_beds(n: float) -> String:
	return "%s %s" % [J.str(n), UITexts.plural(n, "zagon", "zagony", "zagonów")]
