extends RefCounted
## Sekcja „⚙️ Automatyka” w oknach budynków (src/ui/panels/automation.js → deviceSection) – sprzęt, który przejmuje
## codzienną czynność. Jedna lista dla miejsca (kurnik, obora, chlewik, króliki, ogródek, pole, pasieka): kupione ✓,
## do kupienia (cena, opłata dzienna), zablokowane (🔒 który szczebel drzewka). Zakup: polecenie buyDevice.
##
## To nie jest okno (nie dziedziczy po UIPanel – test rejestru okien musi pomijać pliki pomocnicze) – używaj budowniczego:
##   const AutomationSection := preload("res://ui/panels/automation_section.gd")
##   var dev: Control                                     # w build():
##   dev = AutomationSection.build(self, parent, coop_id) # placeId: id kurnika/budynku albo "garden" | "field" | "apiary"
##                                                        # (albo Callable zwracające placeId – gdy miejsce się zmienia)
##   dev.refresh()                                        # w refresh() okna (przebudowa tylko po zmianie „podpisu”)
## Sekcja sama się chowa, gdy miejsce nie istnieje albo nie ma dla niego sprzętu.

const Why := preload("res://ui/why.gd")


## Sekcja z listą urządzeń (VBox: nagłówek, wiersze, przerywana linia).
class DeviceSection extends VBoxContainer:
	var panel: UIPanel
	var place_source: Variant
	var box: VBoxContainer
	var _sig := ""

	func refresh() -> void:
		if Game.sim == null:
			return
		var data: Dictionary = Game.data
		var farm: Dictionary = Game.sim.player()
		var pid: Variant = place_source.call() if place_source is Callable else place_source
		var place: Variant = Automation.find_work_place(data, farm, pid)
		if place == null:
			UIKit.set_visible(self, false)
			return
		var list: Array = Automation.devices_for(data, place.kind)
		UIKit.set_visible(self, list.size() > 0)
		var obj: Variant = place.get("obj")
		var auto: Variant = obj.get("auto") if obj != null else (farm.get("auto", {}).get(place.id) if farm.get("auto") != null else null)
		var unlocked_sig: Array = list.map(func(e: Array) -> bool: return Progression.is_unlocked(data, farm, e[1].get("unlock")))
		var s := "%s|%s|%d|%s" % [place.id, JSON.stringify(auto if auto != null else {}), int(floorf(float(farm.cash) / 5.0)), str(unlocked_sig)]
		if s == _sig:
			return
		_sig = s
		UIKit.clear(box)
		for e in list:
			box.add_child(_row(data, farm, place, obj, e[0], e[1]))

	func _row(data: Dictionary, farm: Dictionary, place: Dictionary, obj: Variant, id: String, d: Dictionary) -> Control:
		var owned := Automation.has_device(farm, obj if obj != null else place.id, id)
		var unlocked := Progression.is_unlocked(data, farm, d.get("unlock"))
		var fee := (" · %s/dzień" % UITexts.zl(d.fee)) if float(d.get("fee", 0.0)) > 0.0 else ""
		var card := UIKit.boxed(null, "ChipGood" if owned else "Inset")
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 10)
		card.add_child(r)
		var icon := UIKit.label(str(d.get("icon", "⚙️")))
		icon.add_theme_font_size_override("font_size", 24)
		icon.custom_minimum_size.x = 32
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(icon)
		var txt := VBoxContainer.new()
		txt.add_theme_constant_override("separation", 0)
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(txt)
		var nm := UIKit.para(str(d.get("name", id)), "Bold")
		txt.add_child(nm)
		txt.add_child(UIKit.para(str(d.get("desc", "")), "Note"))
		var right: Control
		if owned:
			right = UIKit.label("✓ działa" + fee, "NoteGood")
		elif not unlocked:
			right = UIKit.lock_for(data, d.get("unlock"))
		else:
			var cost := float(d.get("cost", 0.0))
			var pid: String = place.id
			var cmd := {"type": "buyDevice", "placeId": pid, "device": id}
			var p := panel
			right = UIKit.button(UITexts.zl(cost) + fee, func() -> void: p.dispatch(cmd), "primary small" if float(farm.cash) >= cost else "small",
				"Kup: %s (%s)" % [d.get("name", id), UITexts.zl(cost)])
			right.set_meta("why", [Why.cash(farm, cost)])
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(right)
		return card


## Buduje sekcję w `parent` i od razu ją wypełnia. Zwraca DeviceSection (Control z metodą refresh()).
static func build(panel: UIPanel, parent: Control, place_id: Variant) -> Control:
	var sec := DeviceSection.new()
	sec.name = "Devices"
	sec.panel = panel
	sec.place_source = place_id
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.add_theme_constant_override("separation", 0)
	var content := UIKit.section(sec, "⚙️ Automatyka")
	content.add_theme_constant_override("separation", 6)
	sec.box = content
	if parent != null:
		parent.add_child(sec)
	sec.refresh()
	return sec
