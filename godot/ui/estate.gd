extends RefCounted
## „Dobytek” – wszystko, co gracz ma, do drugiego rzędu górnego paska (ui/hud.gd): zwierzęta, ule, drzewa i każdy towar
## z zapasów. Rzecz pojawia się na pasku sama, gdy gracz ma jej choć trochę, i znika, gdy się skończy.
##
## entries() → [{ id, icon, name, value, unit, tip, open: [okno, argumenty] | ["branch", gałąź] , low: bool }] w stałej kolejności.

const SPECIES := [
	["rabbit", "rabbits", "🐇", "Króliki"],
	["cow", "cows", "🐄", "Krowy"],
	["pig", "pigs", "🐷", "Świnie"],
]
## Miody i jajka mają po jednym liczniku (rodzaje w podpowiedzi).
const HONEY_ICON := "🍯"


static func _entry(id: String, icon: String, name: String, value: String, open: Array, tip: String = "", unit: String = "") -> Dictionary:
	return {"id": id, "icon": icon, "name": name, "value": value, "unit": unit, "tip": tip if tip != "" else name, "open": open, "low": false}


## Liczba na pasek: 1240 → „1,2 tys.”, ułamki do jednego miejsca.
static func short_qty(v: float) -> String:
	if v >= 10000.0:
		return "%s tys." % J.str(floorf(v / 1000.0))
	return (J.str(J.round(v)) if v >= 100.0 else J.str(J.round(v * 10.0) / 10.0)).replace(".", ",")


static func entries(d: Dictionary, farm: Dictionary, eggs_in_flight: float = 0.0) -> Array:
	var out: Array = []
	var inv: Dictionary = farm.inventory
	_animals(d, farm, out)
	# jajka: zwykłe + rasowe + złote
	var eggs := maxf(0.0, float(inv.get("egg", 0.0)) - eggs_in_flight)
	if farm.coops.size() > 0 or farm.animals.size() > 0 or eggs > 0.0:
		var extra := ""
		if J.truthy(inv.get("eggPremium")):
			extra += " ✨%s" % J.str(inv.eggPremium)
		if J.truthy(inv.get("eggGolden")):
			extra += " 🌟%s" % J.str(inv.eggGolden)
		var stall := float(Goods.stall_qty(farm, "egg"))
		out.append(_entry("eggs", "🥚", "jajka", J.str(eggs) + extra, ["stats", {"tab": "eggs"}],
			"Jajka w spiżarni (zwykłe / ✨ rasowe / 🌟 złote)%s" % (" · na straganie: %s" % J.str(stall) if stall > 0.0 else "")))
	var feed := _entry("feed", "🌾", "pasza", J.str(float(inv.get("feed", 0.0))), ["shop", {}], "Worki paszy dla kur")
	feed.low = farm.coops.size() > 0 and float(inv.get("feed", 0.0)) <= 0.0
	out.append(feed)
	# reszta zapasów w kolejności katalogu (items.json)
	var honey := 0.0
	var honey_tip: Array = []
	var made := 0.0
	var made_tip: Array = []
	for id in d.items:
		if id in ["egg", "eggPremium", "eggGolden", "feed"] or not (d.items[id] is Dictionary):
			continue
		var raw: Variant = inv.get(id)
		if not J.is_number(raw) or float(raw) < 0.05:
			continue
		var it: Dictionary = d.items[id]
		if str(id).begins_with("honey"):
			honey += float(raw)
			honey_tip.append("%s: %s" % [it.name, short_qty(raw)])
			continue
		if J.truthy(it.get("made")) and id != "flour": # wyroby z warsztatów (etap 7.1) – jeden licznik, mąka osobno (to składnik)
			made += float(raw)
			made_tip.append("%s %s: %s" % [it.icon, it.name, short_qty(raw)])
			continue
		var unit := str(it.get("unit", ""))
		var on_stall := float(Goods.stall_qty(farm, id))
		out.append(_entry("milk" if id == "milk" else "item_" + str(id), str(it.get("icon", "📦")), str(it.name).to_lower(), short_qty(raw),
			["farm", {"tab": "milk" if id == "milk" else "store"}],
			"%s: %s %s%s" % [it.name, short_qty(raw), unit, " · na straganie: %s" % short_qty(on_stall) if on_stall > 0.0 else ""]))
	if honey > 0.0:
		out.append(_entry("honey", HONEY_ICON, "miód", short_qty(honey), ["apiary", {}], "Miód (słoiki)\n" + "\n".join(honey_tip)))
	if made > 0.0:
		out.append(_entry("made", "🏺", "wyroby", short_qty(made), ["workshop", {}], "Własne wyroby\n" + "\n".join(made_tip)))
	# dwie rzeczy z tym samym znakiem (🌾 pasza, pszenica, słoma…) → przy liczbie także nazwa
	var seen := {}
	for e in out:
		seen[e.icon] = int(seen.get(e.icon, 0)) + 1
	for e in out:
		if seen[e.icon] > 1 and e.unit == "":
			e.unit = e.name
	return out


static func _animals(d: Dictionary, farm: Dictionary, out: Array) -> void:
	var hens := 0
	var chicks := 0
	var roosters := 0
	for a in farm.animals:
		if a.get("stage") == "chick":
			chicks += 1
		elif a.get("stage") == "adult":
			if a.get("sex") == "hen":
				hens += 1
			else:
				roosters += 1
	if farm.coops.size() > 0 or farm.animals.size() > 0:
		out.append(_entry("hens", "🐔", "kury", "%d/%s" % [hens, J.str(SimState.total_capacity(farm, d))], ["stats", {"tab": "hens"}],
			"Kury / miejsca w kurnikach%s%s" % [" · pisklęta: %d" % chicks if chicks > 0 else "", " · koguty: %d" % roosters if roosters > 0 else ""],
			("+%d🐥" % chicks) if chicks > 0 else ""))
	var count := {}
	var young := {}
	for a in J.nz(farm.get("livestock"), []):
		count[a.species] = int(count.get(a.species, 0)) + 1
		if a.get("role") in ["kit", "calf", "piglet"]:
			young[a.species] = int(young.get(a.species, 0)) + 1
	var room := {}
	for p in Capacity.animal_places(d, farm):
		if not Capacity.is_coop_place(p):
			var s: String = str(Capacity.species_of_place(d, p))
			room[s] = float(room.get(s, 0.0)) + float(Capacity.capacity_of(d, p))
	for sp in SPECIES:
		if count.has(sp[0]) or room.has(sp[0]):
			var y := int(young.get(sp[0], 0))
			out.append(_entry(sp[1], sp[2], str(sp[3]).to_lower(), "%d/%s" % [int(count.get(sp[0], 0)), J.str(room.get(sp[0], 0.0))],
				["branch", "rabbits"] if sp[0] == "rabbit" else (["branch", "pigPen"] if sp[0] == "pig" and Storage.has_building(farm, "pigPen") else ["farm", {"tab": "buildings"}]), "%s / miejsca%s" % [sp[3], " · w tym młode: %d" % y if y > 0 else ""]))
	var hives: int = J.nz(farm.get("hives"), []).size()
	var slots: int = Apiary.hive_slots(d, farm).size()
	if hives > 0 or slots > 0:
		out.append(_entry("hives", "🐝", "ule", "%d/%d" % [hives, maxi(hives, slots)], ["branch", "apiary"], "Rodziny pszczół / miejsca w ulach"))
	var trees: int = J.nz(farm.get("trees"), []).size()
	if trees > 0:
		out.append(_entry("trees", "🌳", "drzewa", str(trees), ["branch", "orchard"], "Drzewa owocowe"))
	var held: int = J.nz(farm.get("holding"), []).size()
	if held > 0:
		out.append(_entry("held", "🚧", "kojec", str(held), ["branch", "holding"], "Zwierzęta w kojcu u sąsiada – czekają na miejsce albo sprzedaż"))
