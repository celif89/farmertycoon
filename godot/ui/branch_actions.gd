extends RefCounted
## Akcje gracza etapu 5 używane w kilku miejscach (okna, klik na mapie) – zawsze przez ui.dispatch (src/ui/branchActions.js).
## Użycie: const BranchActions := preload("res://ui/branch_actions.gd"); BranchActions.catch_swarm(ui)


## Miodobranie z jednego ula albo ze wszystkich (hive_id null) + podsumowanie w dymku.
static func harvest_honey(ui: Node, hive_id: Variant = null) -> Dictionary:
	var r: Dictionary = ui.dispatch({"type": "harvestHoney", "hiveId": hive_id})
	if not r.get("ok", false):
		return r
	var data: Dictionary = Game.data
	var by_type := {}
	var order: Array = []
	var wax := 0.0
	var fresh: Array = []
	for e in r.events:
		if e.type != "honeyHarvested":
			continue
		var ht: String = str(e.honeyType)
		if not by_type.has(ht):
			order.append(ht)
		by_type[ht] = float(by_type.get(ht, 0.0)) + float(e.jars)
		wax += float(J.nz(e.get("wax"), 0.0))
		if J.truthy(e.get("isNew")):
			var nm: String = data.bees.honeyTypes.get(ht, {}).get("name", ht)
			if not fresh.has(nm):
				fresh.append(nm)
	var parts: Array = []
	for ht in order:
		parts.append("%s× %s" % [J.str(by_type[ht]), str(data.bees.honeyTypes.get(ht, {}).get("name", ht)).to_lower()])
	ui.toast("🍯 Miodobranie: %s%s." % [", ".join(parts), (" + %s kg wosku" % J.str(J.round(wax * 10.0) / 10.0)) if wax >= 0.05 else ""], "good", 4000)
	if fresh.size() > 0:
		ui.fx.call("confetti", 40)
		ui.toast("📖 Nowy miód w Księdze miodów: %s!" % ", ".join(fresh), "good", 5000)
	return r


## Łapanie roju (przycisk w oknie pasieki albo stuknięcie roju na drzewie).
static func catch_swarm(ui: Node) -> Dictionary:
	var r: Dictionary = ui.dispatch({"type": "catchSwarm"})
	if r.get("ok", false):
		ui.fx.call("confetti", 30)
		ui.toast("🐝 Złapany! Rój zamieszkał w wolnym ulu – darmowa nowa rodzina.", "good", 4000)
	return r


## Resztki spod jednego domu (stuknięcie wiadra na mapie) albo wszystkie.
static func collect_scraps(ui: Node, house_id: Variant = null) -> Dictionary:
	var r: Dictionary = ui.dispatch({"type": "collectScraps", "houseId": house_id})
	if r.get("ok", false) and r.events.size() > 0:
		var e: Dictionary = r.events[0]
		var b := float(e.get("buckets", 0))
		ui.toast("🪣 Resztki do koryta: %s %s. Świnka zadowolona!%s" % [J.str(b), "wiadro" if b == 1.0 else "wiadra", " Sąsiedzi też." if J.truthy(e.get("rep")) else ""], "good", 2500)
	return r


## Remont zrujnowanej stodoły.
static func repair_ruin(ui: Node, feature_id: String) -> Dictionary:
	var r: Dictionary = ui.dispatch({"type": "repairRuin", "featureId": feature_id})
	if r.get("ok", false):
		ui.fx.call("confetti", 40)
		ui.toast("🔨 Stodoła wyremontowana za %s! Stoi jak nowa." % UITexts.zl(r.events[0].get("price", 0.0)), "good", 4000)
	return r
