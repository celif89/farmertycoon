class_name AiAutomation
extends RefCounted
## Boty i gracz-bot (etap 5.1): obchód gospodarza zamiast pojedynczych kliknięć oraz zakup sprzętu
## automatyzującego, gdy jest odblokowany i stać ich na niego z zapasem. Te same polecenia co gracz.
## Odpowiednik src/sim/ai/automation.js.

# kolejność: najpierw to, co oszczędza najwięcej codziennej roboty
const TASK_ORDER := ["milk", "water", "eggs", "feed", "clean", "weed", "feedBees", "swarm"]


## Czy bot korzysta z obchodu (odblokowany i profil nie zabrania).
static func can_round(data: Dictionary, farm, p) -> bool:
	return not J.eq(p.get("useRound"), false) and J.truthy(Progression.is_unlocked(data, farm, data.automation.round.unlock))


## Obchód (jedno polecenie farmRound) – tylko gdy coś wymaga uwagi (needsRound), jak gracz reagujący na ikony „!”.
## Zwraca true, gdy bot ma obchód (zrobiony albo niepotrzebny) – wtedy nie klika pojedynczych czynności.
static func ai_round(state: Dictionary, data: Dictionary, farm, exec, p) -> bool:
	if not can_round(data, farm, p):
		return false
	if Automation.needs_round(state, data, farm):
		exec.call({"type": "farmRound", "farmId": farm.id})
	return true


static func _option_cmp(a, b) -> float:
	var d: float = a.rank - b.rank
	if d != 0.0 and not is_nan(d):
		return d
	return a.def.cost - b.def.cost


## Raz dziennie: co najwyżej jedno urządzenie, gdy gotówka > koszt × automationCashFactor + bufor.
static func ai_buy_devices(data: Dictionary, farm, exec, free, p) -> void:
	if J.eq(p.get("automation"), false):
		return
	var factor: float = J.nz(p.get("automationCashFactor"), 4.0)
	var options: Array = []
	for place in Automation.work_places(data, farm):
		var o: Variant = place.get("obj")
		var busy := true
		if place.kind == "coop":
			busy = false
			for a in farm.animals:
				if J.eq(a.get("coopId"), o.id):
					busy = true
					break
		elif o != null:
			var herd: Array = Rabbits.rabbits_in(farm, o.id) if place.kind == "hutch" else Livestock.beasts_in(farm, o.id)
			busy = herd.size() > 0
		if not busy:
			continue
		for e in Automation.devices_for(data, place.kind):
			var id: Variant = e[0]
			var def: Variant = e[1]
			if Automation.has_device(farm, o if o != null else place.id, id) or not J.truthy(Progression.is_unlocked(data, farm, def.get("unlock"))):
				continue
			if place.kind == "field":
				var n := 0
				for b in J.nz(farm.get("beds"), []):
					if not J.truthy(b.get("garden")):
						n += 1
				if n < 4:
					continue
			options.append({"place": place, "id": id, "def": def, "rank": float(J.index_of(TASK_ORDER, def.get("task")))})
	J.sort(options, _option_cmp)
	var pick: Variant = null
	for x in options:
		if free.call() > x.def.cost * factor:
			pick = x
			break
	if pick != null:
		exec.call({"type": "buyDevice", "farmId": farm.id, "placeId": pick.place.id, "device": pick.id})
