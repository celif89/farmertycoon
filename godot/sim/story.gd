extends RefCounted
## Etap 6.1 (tylko Godot): fabuła „Zeszyt dziadka”. Dane: story.json, stan: farm.story (tylko gospodarstwo gracza).
##
## Rozdział przechodzi przez fazy:
##   wait (czekamy na poziom / dni przerwy) → intro (rozmowa, czasem z wyborem) → goal (cel, bez terminu)
##   → outro (rozmowa po celu, potem nagroda i kartka) → następny rozdział … → end (koniec wydanych rozdziałów).
## Nowe rozdziały dopisane w story.json podejmą grę zapisaną w fazie end.
##
## Polecenia: storyNext { choice? } – gracz przeczytał rozmowę (intro albo outro); setStory { on } – wyłącz / włącz fabułę.
## Zdarzenia: storyTalk { chapter, phase }, storyGoal, storyChapterDone { chapter, … }.

const Region := preload("res://sim/region.gd")
const Deals := preload("res://sim/deals.gd")
const Contracts := preload("res://sim/contracts.gd")
const Bank := preload("res://sim/bank.gd")
const Processing := preload("res://sim/processing.gd")
const Agromax := preload("res://sim/agromax.gd")
const Glory := preload("res://sim/glory.gd")
const League := preload("res://sim/league.gd")
const Manager := preload("res://sim/manager.gd")
const TICK_MIN := 10.0


static func handlers() -> Dictionary:
	return {"storyNext": cmd_next, "setStory": cmd_set_story}


static func _fail(error: Variant) -> Dictionary:
	return {"ok": false, "error": error}


static func ensure(state: Dictionary, data: Dictionary, on: bool) -> void:
	for farm in state.farms:
		if not J.eq(farm.get("ownerType"), "player"):
			continue
		if not farm.get("story") is Dictionary:
			farm["story"] = {"on": on, "chapter": data.story.chapters[0].id, "phase": "wait", "since": 0.0, "base": 0.0, "flags": {}, "choices": {}, "done": []}
		# dopisano nowe rozdziały – fabuła rusza dalej
		var S: Dictionary = farm.story
		if S.phase == "end":
			var next: Variant = _next_after(data, S.chapter)
			if next != null:
				S.chapter = next
				S.phase = "wait"


static func chapter_def(data: Dictionary, id: Variant) -> Variant:
	return J.find(data.story.chapters, func(c): return J.eq(c.id, id))


static func _next_after(data: Dictionary, id: Variant) -> Variant:
	var list: Array = data.story.chapters
	for i in list.size() - 1:
		if J.eq(list[i].id, id):
			return list[i + 1].id
	return null


## Fabuła gospodarstwa, jeśli jest włączona (inaczej null).
static func running(farm: Variant) -> Variant:
	var S: Variant = farm.get("story") if farm is Dictionary else null
	return S if S is Dictionary and J.truthy(S.on) else null


## Kwestie rozmowy dla decyzji gracza: [{ who, icon, role, text }].
static func lines(data: Dictionary, S: Dictionary, list: Variant) -> Array:
	var out: Array = []
	for l in J.nz(list, []):
		if l.has("if") and not J.truthy(S.flags.get(l["if"])):
			continue
		if l.has("ifNot") and J.truthy(S.flags.get(l.ifNot)):
			continue
		out.append(line(data, l))
	return out


static func line(data: Dictionary, l: Dictionary) -> Dictionary:
	var p: Dictionary = data.story.people[l.who]
	return {"who": p.name, "icon": p.icon, "role": p.role, "text": l.text}


# ---------- cel ----------

## Licznik celu od początku gry (postęp = licznik − base).
static func _counter(data: Dictionary, farm: Dictionary, goal: Dictionary) -> float:
	var R: Dictionary = farm.region
	match goal.type:
		"trip":
			return J.nz(R.visits.get(goal.village), 0.0)
		"contract":
			return J.nz(R.done.get(goal.village), 0.0)
		"trust":
			return Deals.trust(farm, goal.village)
		"account":
			return 1.0 if J.truthy(farm.bank.account) else 0.0
		"bill":
			return float(farm.bank.bill.paid) if farm.bank.bill != null else 0.0
		"workshop":
			return float(Processing.workshops(data, farm).size())
		"make":
			return Processing.made_total(farm)
		"makeKinds":
			return float(farm.workshop.made.size())
		"sellMade":
			var sum := 0.0
			for v in data.region.order:
				sum += float(J.nz(R.soldCats.get("%s:homemade" % v), 0.0))
			return sum
		"agroOwn":
			return float(Agromax.own_villages(data, farm))
		"agroStop":
			return float(R.agro.stopped)
		"agroTasting":
			return float(R.agro.tastings)
		"agroFest":
			return float(R.agro.fests)
		"leagueJoin":
			return 1.0 if League.of(farm) != null and J.truthy(farm.league.joined) else 0.0
		"leaguePoints":
			return float(farm.league.points) if League.of(farm) != null else 0.0
		"leagueWin":
			return float(farm.league.medals["1"]) if League.of(farm) != null else 0.0
		"managerDays":
			return float(farm.manager.days) if Manager.of(farm) != null else 0.0
		"glorySteps":
			return float(farm.glory.steps.size()) if Glory.of(farm) != null else 0.0
		"contractAny":
			var n := 0.0
			for v in R.done:
				n += float(R.done[v])
			return n
		"tour":
			# wsie odwiedzone od początku rozdziału
			return float(data.region.order.filter(func(v): return float(J.nz(R.visits.get(v), 0.0)) > float(J.nz(J.nz(farm.story.get("tour"), {}).get(v), 0.0))).size())
		"trustAll":
			return float(data.region.order.filter(func(v): return Deals.trust(farm, v) + 1e-6 >= float(goal.min)).size())
	if goal.has("cats"):
		var s := 0.0
		for c in goal.cats:
			s += J.nz(R.soldCats.get(goal.village + ":" + c), 0.0)
		return s
	return J.nz(R.sold.get(goal.village), 0.0)


## Te cele liczą stan, a nie przyrost od początku rozdziału.
static func _absolute(goal: Dictionary) -> bool:
	return ["trust", "trustAll", "account", "bill", "tour", "workshop", "makeKinds", "agroOwn", "leagueJoin", "leaguePoints", "glorySteps"].has(goal.type)


static func _target(data: Dictionary, farm: Dictionary, goal: Dictionary) -> float:
	match goal.type:
		"trust":
			return float(goal.min)
		"trustAll", "tour":
			return float(data.region.order.size())
		"bill":
			return float(farm.bank.bill.total) if farm.bank.bill != null else float(goal.amount)
	return float(J.nz(goal.get("amount"), 1.0))


## Wieś, którą warto pokazać na mapie: z celu, a przy celu o wielu wsiach – pierwsza, w której jest coś do zrobienia. „” = cel nie dotyczy wsi (bank, warsztat, AGROMAX).
static func goal_village(data: Dictionary, farm: Dictionary, goal: Dictionary) -> String:
	if goal.has("village"):
		return goal.village
	if ["account", "bill", "workshop", "make", "makeKinds", "agroOwn", "agroTasting", "agroFest", "leagueJoin", "leaguePoints", "leagueWin", "managerDays", "glorySteps"].has(goal.type):
		return ""
	if goal.type == "agroStop":
		return farm.region.agro.bus.village if farm.region.agro.bus != null else ""
	for v in data.region.order:
		match goal.type:
			"trustAll":
				if Deals.trust(farm, v) + 1e-6 < float(goal.min):
					return v
			"tour":
				if float(J.nz(farm.region.visits.get(v), 0.0)) <= float(J.nz(J.nz(farm.story.get("tour"), {}).get(v), 0.0)):
					return v
			"contractAny":
				if farm.region.contracts.has(v) or farm.region.offers.has(v):
					return v
	return data.region.order[0]


## Postęp bieżącego celu: { type, text, hint, village, money, value, target } albo null (nie ma teraz celu).
static func goal_progress(data: Dictionary, farm: Dictionary) -> Variant:
	var S: Variant = running(farm)
	if S == null or S.phase != "goal":
		return null
	var g: Dictionary = chapter_def(data, S.chapter).goal
	var target := _target(data, farm, g)
	return {"type": g.type, "text": g.text, "hint": g.get("hint", ""), "village": goal_village(data, farm, g), "money": ["sell", "bill", "sellMade"].has(g.type),
		"value": clampf(_counter(data, farm, g) - float(S.base), 0.0, target), "target": target}


# ---------- czas ----------

static func story_minute(state: Dictionary, data: Dictionary, events: Array) -> void:
	if not state.get("region") is Dictionary or fmod(state.time.minute, TICK_MIN) != 0.0:
		return
	for farm in state.farms:
		var S: Variant = running(farm)
		if S == null or not Region.active(state, farm) or J.truthy(farm.get("bankrupt")):
			continue
		if S.phase == "wait" and _ready(state, data, farm, S):
			S.phase = "intro"
			events.append({"type": "storyTalk", "farmId": farm.id, "chapter": S.chapter, "phase": "intro"})
		elif S.phase == "goal":
			var p: Dictionary = goal_progress(data, farm)
			if p.value + 1e-6 >= p.target:
				S.phase = "outro"
				events.append({"type": "storyTalk", "farmId": farm.id, "chapter": S.chapter, "phase": "outro"})
			elif p.type == "contract":
				Contracts.ensure_offer(state, data, farm, p.village, events)
			elif p.type == "agroStop" and Region.hours_ok(state, data):
				Agromax.ensure_bus(state, data, farm, events)


static func _ready(state: Dictionary, data: Dictionary, farm: Dictionary, S: Dictionary) -> bool:
	# rozmowy zaczynają się w dzień
	if not Region.hours_ok(state, data) or not Region.is_open(state, data, farm):
		return false
	var w: Dictionary = chapter_def(data, S.chapter).when
	return float(farm.level) >= float(w.get("level", 1.0)) and GameTime.day_of(state.time.minute, data) >= S.since + float(w.get("afterDays", 0.0))


# ---------- polecenia ----------

static func _add_mods(farm: Dictionary, mods: Variant) -> void:
	if mods == null:
		return
	if farm.get("mods") == null:
		farm["mods"] = []
	for m in mods:
		farm.mods.append({"param": m.param, "op": m.op, "value": m.value})


static func _add_rep(farm: Dictionary, n: Variant) -> void:
	farm.reputation = clampf(farm.reputation + J.nz(n, 0.0), 0.0, 100.0)


static func cmd_next(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var S: Variant = running(farm)
	if S == null or not ["intro", "outro"].has(S.phase):
		return _fail("noTalk")
	var ch: Dictionary = chapter_def(data, S.chapter)
	var events: Array = []
	if S.phase == "intro":
		var bill := float(J.nz(ch.goal.get("amount"), 0.0))
		if ch.has("choice"):
			var o: Variant = J.find(ch.choice.options, func(x): return J.eq(x.id, cmd.get("choice")))
			if o == null:
				return _fail("needChoice")
			var cash: float = J.nz(o.get("cash"), 0.0)
			if cash < 0.0 and not Economy.can_spend(data, farm, -cash):
				return _fail("notEnoughCash")
			if cash < 0.0:
				Economy.spend(farm, -cash, "other")
			elif cash > 0.0:
				Economy.earn(farm, cash, "other")
			_add_rep(farm, o.get("rep"))
			_add_mods(farm, o.get("mods"))
			if o.has("score"):
				Bank.add_score(data, farm, float(o.score), events)
			if o.has("trust"):
				for v in data.region.order:
					Deals.add_trust(data, farm, v, float(o.trust), events, true)
			if o.has("bill"):
				bill = float(o.bill)
			S.flags[o.flag] = true
			S.choices[ch.id] = o.id
		S.phase = "goal"
		match ch.get("opens"):
			"agromax":
				Agromax.open_store(state, data, farm, events)
			"league":
				Glory.open(state, data, farm, events)
			"manager":
				Manager.open(data, farm, events)
			"smile":
				if League.of(farm) != null:
					farm.league.smile = true
		if ch.goal.type == "bill":
			Bank.set_bill(farm, ch.goal.bill, bill)
		elif ch.goal.type == "tour":
			S["tour"] = farm.region.visits.duplicate()
		S.base = 0.0 if _absolute(ch.goal) else _counter(data, farm, ch.goal)
		if ch.goal.type == "contract":
			Contracts.ensure_offer(state, data, farm, ch.goal.village, events)
		events.append({"type": "storyGoal", "farmId": farm.id, "chapter": ch.id, "text": ch.goal.text})
		return {"ok": true, "events": events}
	var gift := _reward(state, data, farm, ch.reward, events)
	# skutek decyzji, który działa dopiero po ukończeniu rozdziału (np. gdy spiżarnia już stoi)
	if ch.has("choice"):
		for o in ch.choice.options:
			if J.eq(o.id, S.choices.get(ch.id)):
				_add_mods(farm, o.get("later"))
	S.done.append(ch.id)
	S.since = GameTime.day_of(state.time.minute, data)
	var next: Variant = _next_after(data, ch.id)
	if next == null:
		S.phase = "end"
	else:
		S.chapter = next
		S.phase = "wait"
	events.append({"type": "storyChapterDone", "farmId": farm.id, "chapter": ch.id, "title": ch.title, "gift": gift, "last": next == null})
	return {"ok": true, "events": events}


## Nagroda rozdziału. Zwraca krótką informację, co trafiło do gracza ("hen" | "cash" | "").
static func _reward(state: Dictionary, data: Dictionary, farm: Dictionary, r: Dictionary, events: Array) -> String:
	var cash: float = J.nz(r.get("cash"), 0.0)
	var gift := "cash" if cash > 0.0 else ""
	_add_rep(farm, r.get("rep"))
	_add_mods(farm, r.get("mods"))
	if r.has("hen"):
		var coop: Variant = J.find(farm.coops, func(c): return J.truthy(SimState.coop_has_room(farm, c, data)))
		if coop != null:
			SimState.create_animal(state, data, farm, coop.id, {"breed": r.hen.breed, "origin": "gift"})
			gift = "hen"
		else:
			cash += float(r.hen.elseCash)
			gift = "cash"
	for item in J.nz(r.get("items"), {}):
		farm.inventory[item] = J.nz(farm.inventory.get(item), 0.0) + float(r["items"][item])
	if cash > 0.0:
		Economy.earn(farm, cash, "prizes")
	if r.has("xp"):
		Progression.add_xp_raw(data, farm, float(r.xp), "story", events)
	return gift


static func cmd_set_story(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not farm.get("story") is Dictionary:
		return _fail("noTalk")
	farm.story.on = J.truthy(cmd.get("on"))
	return {"ok": true, "events": [{"type": "storySet", "farmId": farm.id, "on": farm.story.on}]}
