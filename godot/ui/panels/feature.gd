extends UIPanel
## Okno cechy działki (src/ui/panels/feature.js, etap 5): staw, łąka kwietna, stary sad, skraj lasu, zrujnowana stodoła.
## Ruina: koszt remontu i przycisk (repairRuin). Stary sad: przejście do okna sadu. Łąka i las: przejście do pasieki.
## args: {id: id cechy działki (farm.features)}

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")
const BranchActions := preload("res://ui/branch_actions.gd")

var box: VBoxContainer


func _fid() -> String:
	return str(args.get("id", ""))


func _feature() -> Variant:
	for f in player.get("features", []):
		if f.id == _fid():
			return f
	return null


func title() -> String:
	var f: Variant = _feature()
	var info := UITexts.feature_info(data, f.type if f != null else null)
	var nm: String = info.name
	return "%s %s" % [info.icon, nm.substr(0, 1).to_upper() + nm.substr(1)]


func kind() -> String:
	return "feature:%s" % _fid()


func width() -> float:
	return 460.0


func build(b: VBoxContainer) -> void:
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	b.add_child(box)


func refresh() -> void:
	var farm := player
	var d := data
	var f: Variant = _feature()
	if not changed("all", [f != null, floorf(float(farm.cash)), farm.get("trees", []).size()]):
		return
	P3.wipe(box)
	if f == null:
		note(box, "Tego miejsca już nie ma (np. stodoła została wyremontowana).")
		return
	var info := UITexts.feature_info(d, f.type)
	# opis w ramce z dużą ikoną
	var top := P3.card(box, "")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	top.add_child(h)
	var ic := UIKit.label(info.icon)
	ic.add_theme_font_size_override("font_size", 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var desc := UIKit.para(info.desc)
	desc.add_theme_font_size_override("font_size", 14)
	h.add_child(desc)
	var fid: String = f.id
	match str(f.type):
		"ruinedBarn":
			var def: Dictionary = d.worldgen.features.defs.ruinedBarn
			var price := float(Starts.ruin_repair_price(d, f))
			var bdef: Variant = d.buildings.get(def.building)
			var full := float(bdef.levels[0].cost) if bdef != null else 0.0
			var s := section("Remont", box)
			note(s, "Remont kosztuje %s – nowa stodoła to %s. Po remoncie stoi tu zwykła stodoła na siano i słomę." % [UITexts.zl(price), UITexts.zl(full)])
			var b := button("🔨 Wyremontuj (%s)" % UITexts.zl(price), func() -> void:
				if BranchActions.repair_ruin(ui, fid).get("ok", false):
					close(), "primary")
			UIKit.gate(b, [Why.cash(farm, price)])
			buttons(s).add_child(b)
		"oldOrchard":
			buttons(box).add_child(button("🍎 Otwórz sad", func() -> void: ui.open_panel("orchard"), "primary"))
		"flowerMeadow", "forestEdge":
			note(box, "Pszczoły z twoich uli korzystają z tego miejsca same – wystarczy pasieka w pobliżu.")
			buttons(box).add_child(button("🐝 Pasieka", func() -> void: ui.open_panel("apiary")))
