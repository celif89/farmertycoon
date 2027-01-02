extends RefCounted
## „Czego brakuje?” – krótkie powody, dla których przycisk jest wyszarzony albo rzecz zamknięta (za mało pieniędzy,
## nieodkryty szczebel Rozwoju, za niski poziom). Używaj przez UIKit.gate(przycisk, [powody]) i UIKit.lock_for(dane, funkcja).
## Powód to tekst, "" (nie przeszkadza) albo Callable – liczony dopiero przy pokazaniu dymka, więc kwoty są zawsze aktualne.


## Za mało gotówki: "" gdy wystarcza.
static func cash(farm: Dictionary, price: Variant) -> Variant:
	if float(farm.cash) >= float(price):
		return ""
	return cash_text.bind(float(price))


static func cash_text(price: float) -> String:
	var have := float(Game.sim.player().cash) if Game.sim != null else 0.0
	if have >= price:
		return ""
	return "💰 Brakuje %s (koszt %s, masz %s)." % [UITexts.zl(price - have), UITexts.zl(price), UITexts.zl(have)]


## Zamknięta funkcja (drzewko Rozwoju albo poziom gospodarza): "" gdy odblokowana.
static func unlock(data: Dictionary, farm: Dictionary, feature: Variant) -> Variant:
	if Progression.is_unlocked(data, farm, feature):
		return ""
	return unlock_text.bind(feature)


static func unlock_text(feature: Variant) -> String:
	if Game.sim == null:
		return ""
	var d: Dictionary = Game.data
	var farm: Dictionary = Game.sim.player()
	if Progression.is_unlocked(d, farm, feature):
		return ""
	var rungs := Progression.rungs_for(d, feature)
	if rungs.is_empty():
		var lvl: float = Progression.unlock_level(d, feature)
		return "⭐ Potrzebny poziom %s (masz %s). %s" % [J.str(lvl), J.str(farm.level), xp_text(d, farm)]
	return rung_text(d, farm, rungs[0])


## Co trzeba zrobić, żeby mieć dany szczebel: które szczeble po kolei, ile punktów i złotówek, jakie warunki.
static func rung_text(d: Dictionary, farm: Dictionary, id: String) -> String:
	var r: Dictionary = Progression.rung_def(d, id)
	if Scenarios.scenario_forbids_branch(Game.sim.state, d, r.branch.id):
		return "🔒 W tym scenariuszu gałąź „%s” jest zamknięta." % r.branch.name
	var names: Array = []
	var pts := 0.0
	var zl := 0.0
	var needs: Array = []
	for i in int(r.step) + 1:
		var s: Dictionary = r.branch.rungs[i]
		if Progression.owns_rung(farm, s.id):
			continue
		names.append("„%s”" % s.name)
		pts += float(J.nz(s.get("points"), 1.0))
		zl += float(J.nz(s.get("cash"), 0.0))
		for q in J.nz(s.get("requires"), []):
			if not Progression._requirement_met(farm, q):
				needs.append(requirement_text(d, q))
	var have: float = J.nz(farm.get("development", {}).get("points"), 0.0)
	var out: Array = ["🌳 Odblokuj w Rozwoju: %s %s → %s." % [r.branch.icon, r.branch.name, ", potem ".join(names)]]
	out.append("Koszt: %s pkt rozwoju%s. Masz %s pkt%s." % [J.str(pts), " i %s" % UITexts.zl(zl) if zl > 0.0 else "", J.str(have), " i %s" % UITexts.zl(farm.cash) if zl > 0.0 else ""])
	if not needs.is_empty():
		out.append("Potrzeba też: %s." % "; ".join(needs))
	if have < pts:
		out.append("Każdy nowy poziom daje 1 pkt. " + xp_text(d, farm))
	return "\n".join(out)


## Czego brakuje do umiejętności: wcześniejsze umiejętności albo punkt.
static func skill_text(id: String) -> String:
	if Game.sim == null:
		return ""
	var d: Dictionary = Game.data
	var farm: Dictionary = Game.sim.player()
	var before: Array = []
	for q in Progression.skill_node(d, id).requires:
		if not (farm.get("skills", []) as Array).has(q):
			before.append("„%s”" % Progression.skill_node(d, q).name)
	if not before.is_empty():
		return "🔒 Najpierw weź: %s." % ", ".join(before)
	return "⭐ Brakuje punktów umiejętności. Każdy nowy poziom daje 1 pkt. " + xp_text(d, farm)


static func xp_text(d: Dictionary, farm: Dictionary) -> String:
	if float(farm.level) >= float(d.progression.maxLevel):
		return ""
	var lp := Progression.level_progress(d, farm)
	return "Do następnego poziomu: %s PD." % J.str(ceilf(maxf(0.0, float(lp.need) - float(lp.into))))


## Opis warunku szczebla po polsku (np. „łąka albo 10 kostek siana”).
static func requirement_text(d: Dictionary, req: Dictionary) -> String:
	if req.get("rung") != null:
		var r: Variant = Progression.rung_def(d, req.rung)
		return "%s %s: %s" % [r.branch.icon, r.branch.name, r.name] if r != null else str(req.rung)
	if req.get("anyOf") != null:
		return " albo ".join((req.anyOf as Array).map(func(q: Dictionary) -> String: return requirement_text(d, q)))
	if req.get("item") != null:
		var it: Variant = d.items.get(req.item)
		return "%s × %s w magazynie" % [J.str(J.nz(req.get("qty"), 1.0)), it.name if it != null else str(req.item)]
	return ""


## Brakuje towaru: "" gdy jest dość.
static func item(farm: Dictionary, id: String, need: float, where: String = "") -> Variant:
	var have := float(J.nz(farm.inventory.get(id), 0.0))
	if have >= need:
		return ""
	return "📦 Potrzeba: %s (masz %s).%s" % [UITexts.qty_text(id, need), J.str(J.round(have * 10.0) / 10.0).replace(".", ","), " " + where if where != "" else ""]


## Powód pokazywany tylko wtedy, gdy warunek jest spełniony (krótszy zapis w oknach).
static func when(blocked: bool, text: String) -> String:
	return text if blocked else ""


## Treść dymka dla przycisku, kłódki albo innej kontrolki ("" = bez dymka). BBCode. Najpierw powody, potem zwykły opis.
static func tip_of(c: Control) -> String:
	var lines: Array = []
	for r in c.get_meta("why", []):
		var t := str((r as Callable).call()) if r is Callable else str(r)
		if t != "" and not lines.has(t):
			lines.append(t)
	var own := c.get_tooltip()
	if own != "":
		lines.append(own)
	return "\n".join(lines.map(func(t: String) -> String: return UITexts.bb(t)))
