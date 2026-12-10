extends UIPanel
## Tymczasowy kojec (src/ui/panels/holding.js, etap 5.1): zwierzęta, które nie zmieściły się w budynkach (np. stary zapis
## z przepełnioną klatką). Trzyma je sąsiad – nie jedzą naszych zapasów. Można je sprzedać do skupu albo przenieść,
## gdy zrobi się miejsce. Polecenia: holdingSell {animalId | all}, holdingPlace {animalId, placeId}.

const K := preload("res://ui/panels/p1_kit.gd")
const SPECIES_ICON := {"hen": "🐔", "rabbit": "🐇", "pig": "🐖", "cow": "🐄"}

var box: VBoxContainer


func title() -> String:
	return "🚧 Tymczasowy kojec"


func width() -> float:
	return 520.0


func build(b: VBoxContainer) -> void:
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	b.add_child(box)


static func animal_label(entry: Dictionary) -> String:
	var a: Dictionary = entry.animal
	if entry.get("kind") == "hen":
		return "pisklę" if a.get("stage") == "chick" else ("kogut" if a.get("sex") == "rooster" else "kura")
	return UITexts.ROLE_NAMES.get(a.get("role"), str(a.get("role")))


func _place_name(farm: Dictionary, place: Dictionary) -> String:
	if place.get("nest") is Array:
		return "🏠 Kurnik %d" % (farm.coops.find(place) + 1)
	var def: Variant = data.buildings.get(str(place.get("type")))
	return "%s %s" % [UITexts.BUILDING_ICONS.get(place.get("type"), "🏚️"), def.get("name", place.get("type")) if def is Dictionary else str(place.get("type"))]


func refresh() -> void:
	var farm: Dictionary = player
	var entries: Array = farm.get("holding", []) if farm.get("holding") != null else []
	var places: Array = Capacity.animal_places(data, farm)
	var sig := JSON.stringify([entries.map(func(e: Dictionary) -> Variant: return e.animal.get("id")),
		places.map(func(p: Dictionary) -> Array: return [p.id, Capacity.used_places(farm, p), Capacity.capacity_of(data, p)]), floorf(float(farm.cash))])
	if not changed("all", sig):
		return
	UIKit.clear(box)
	if entries.is_empty():
		var ok := UIKit.boxed(box, "ChipGood")
		ok.add_child(UIKit.para("Kojec jest pusty – wszystkie zwierzęta mieszczą się w budynkach. 👍", "NoteGood"))
		return
	var total := 0.0
	for e in entries:
		total += float(J.nz(Holding.holding_price(state, data, farm, e), 0.0))
	var warn := UIKit.boxed(box, "ChipGold")
	warn.add_child(UIKit.para("Te zwierzęta (%d) nie zmieściły się w budynkach – przechowuje je sąsiad. Nie jedzą Twoich zapasów, ale też nic nie dają. Sprzedaj je do skupu albo zrób miejsce (rozbudowa, nowy budynek, sprzedaż) i przenieś." % entries.size(), "NoteWarn"))
	# komunikat o sprzedaży pokazuje GameEvents (zdarzenie holdingSold)
	var s1 := section("Wszystkie naraz", box)
	buttons(s1).add_child(K.act(self, "💰 Sprzedaj wszystkie do skupu (%d) – %s" % [entries.size(), UITexts.zl(total)], {"type": "holdingSell", "all": true}, "primary small"))
	var s2 := section("Zwierzęta w kojcu", box)
	s2.add_theme_constant_override("separation", 5)
	for e in entries:
		var a: Dictionary = e.animal
		var sp: Variant = Holding.holding_species(e)
		var price := float(J.nz(Holding.holding_price(state, data, farm, e), 0.0))
		var r := K.card_row(s2, "Inset", 8)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(v)
		var age := (", %s" % UITexts.age_text(float(a.ageDays))) if a.get("ageDays") != null else ""
		v.add_child(UIKit.rich("[b]%s %s[/b] – %s%s" % [SPECIES_ICON.get(sp, "🐾"), UITexts.bb(a.get("name", animal_label(e))), animal_label(e), age]))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 4)
		row.add_theme_constant_override("v_separation", 4)
		v.add_child(row)
		var aid: Variant = a.get("id")
		row.add_child(K.act(self, "Sprzedaj (%s)" % UITexts.zl(price), {"type": "holdingSell", "animalId": aid}, "tiny"))
		var n := 0
		for p in places:
			if n >= 3:
				break
			if Capacity.species_of_place(data, p) != sp or Capacity.used_places(farm, p) >= Capacity.capacity_of(data, p):
				continue
			n += 1
			row.add_child(K.act(self, "➜ %s (%s/%s)" % [_place_name(farm, p), J.str(Capacity.used_places(farm, p)), J.str(Capacity.capacity_of(data, p))],
				{"type": "holdingPlace", "animalId": aid, "placeId": p.id}, "soft tiny"))
