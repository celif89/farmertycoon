extends RefCounted
## Etap 7.2 (tylko Godot): AGROMAX – wielki sklep przy skrzyżowaniu jako konkurent. Dane: agromax.json.
## Stan: farm.region.agro = { open, share: {wieś: 0..100 – ilu klientów jeździ do AGROMAX-u}, promo, nextPromo, bus, nextBus,
##   posters: {wieś: do którego dnia}, tasted: {wieś: dzień}, festDay, watch: {on, keep}, stopped, tastings, fests }.
##   promo: { i (numer w promo.list), cat, from, until }, bus: { village, until }.
##
## Zasady (nie zmieniaj ich bez powodu – gra ma być przytulna):
##   - AGROMAX obniża ceny tylko we wsiach i tylko za zwykłe towary. Własnych wyrobów i cen z umów nie rusza, targ i skup zostają bez zmian,
##   - każda zapowiedź (gazetka, autobus) przychodzi wcześniej i da się na nią odpowiedzieć zwykłą grą: dostawą, umową, wyrobem,
##   - nic nie przepada na zawsze: klienci wracają, gdy gracz znów przyjeżdża.
##
## Polecenia: agroTasting { village }, agroPosters { village }, agroFest, setAgroWatch { on, keep? } – „Krysia pilnuje” (automatyzacja).
## Zdarzenia: agroOpen, agroTier { village, tier, up }, agroPromo, agroPromoEnd, agroBus, agroBusGone, agroBusEmpty, agroTasted, agroPosted, agroFest.
## Ten plik nie zna region.gd (to region.gd korzysta z niego przy wycenie i po dojechaniu kursu).

const Deals := preload("res://sim/deals.gd")


static func handlers() -> Dictionary:
	return {"agroTasting": cmd_tasting, "agroPosters": cmd_posters, "agroFest": cmd_fest, "setAgroWatch": cmd_watch}


static func _fail(error: Variant, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


# ---------- stan ----------

static func ensure(farm: Dictionary, data: Dictionary) -> void:
	var R: Dictionary = farm.region
	if not R.get("agro") is Dictionary:
		R["agro"] = {"open": false, "share": {}, "promo": null, "nextPromo": 0.0, "bus": null, "nextBus": 0.0, "posters": {}, "tasted": {},
			"festDay": null, "watch": {"on": false, "keep": float(data.agromax.watch.keep)}, "stopped": 0.0, "tastings": 0.0, "fests": 0.0}


## AGROMAX gospodarstwa, jeśli już działa (inaczej null).
static func of(farm: Variant) -> Variant:
	var R: Variant = farm.get("region") if farm is Dictionary else null
	var A: Variant = R.get("agro") if R is Dictionary else null
	return A if A is Dictionary and J.truthy(A.open) else null


static func open_store(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	if of(farm) != null:
		return
	ensure(farm, data)
	var A: Dictionary = farm.region.agro
	var day := GameTime.day_of(state.time.minute, data)
	A.open = true
	A.nextPromo = day + float(data.agromax.promo.first)
	A.nextBus = day + float(data.agromax.bus.first)
	for v in data.region.order:
		A.share[v] = float(data.agromax.start)
	events.append({"type": "agroOpen", "farmId": farm.id})


static func share(data: Dictionary, farm: Dictionary, village: String) -> float:
	return float(J.nz(farm.region.agro.share.get(village), float(data.agromax.start)))


static func tier_index(data: Dictionary, farm: Dictionary, village: String) -> int:
	var s := share(data, farm, village)
	var out := 0
	for i in data.agromax.tiers.size():
		if s >= float(data.agromax.tiers[i].min):
			out = i
	return out


static func tier(data: Dictionary, farm: Dictionary, village: String) -> Dictionary:
	return data.agromax.tiers[tier_index(data, farm, village)]


## Ile wsi kupuje u swoich (najlepszy próg).
static func own_villages(data: Dictionary, farm: Dictionary) -> int:
	return data.region.order.filter(func(v: String) -> bool: return tier_index(data, farm, v) == 0).size() if of(farm) != null else 0


static func _change(data: Dictionary, farm: Dictionary, village: String, d: float, events: Array) -> void:
	var A: Dictionary = farm.region.agro
	var before := tier_index(data, farm, village)
	A.share[village] = clampf(share(data, farm, village) + d, 0.0, float(data.agromax.max))
	var now := tier_index(data, farm, village)
	if now != before:
		events.append({"type": "agroTier", "farmId": farm.id, "village": village, "tier": now, "up": now > before})


## Klienci wracają do nas (parametr agroCut – skutek decyzji z fabuły).
static func _win(data: Dictionary, farm: Dictionary, village: String, n: float, events: Array) -> void:
	_change(data, farm, village, -float(Params.param(data, farm, "agroCut", n)), events)


# ---------- ceny ----------

static func _day(state: Dictionary, data: Dictionary) -> float:
	return GameTime.day_of(state.time.minute, data)


## Trwająca promocja z gazetki albo null (zapowiedziana na jutro jeszcze nie działa).
static func promo_now(state: Dictionary, data: Dictionary, farm: Dictionary) -> Variant:
	var A: Variant = of(farm)
	if A == null or A.promo == null:
		return null
	var day := _day(state, data)
	return A.promo if day >= float(A.promo.from) and day <= float(A.promo.until) else null


static func promo_def(data: Dictionary, promo: Dictionary) -> Dictionary:
	return data.agromax.promo.list[int(promo.i)]


## Mnożnik ceny we wsi: próg klientów i promocja. Własnych wyrobów nie dotyczy.
static func price_factor(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, cat: String) -> float:
	if of(farm) == null or data.agromax.immune.has(cat):
		return 1.0
	var i := tier_index(data, farm, village)
	var f := float(data.agromax.tiers[i].price)
	var p: Variant = promo_now(state, data, farm)
	if p != null and i > 0 and p.cat == cat:
		f *= float(data.agromax.promo.factor)
	return f


## Czy ten towar ma dziś w tej wsi niższą cenę przez gazetkę (znaczek 📰 w oknie okolicy).
static func in_promo(state: Dictionary, data: Dictionary, farm: Dictionary, village: String, item: String) -> bool:
	var p: Variant = promo_now(state, data, farm) if of(farm) != null else null
	return p != null and tier_index(data, farm, village) > 0 and str(Goods.trade_def(data, item).cat) == str(p.cat)


# ---------- odpowiedź gracza ----------

## O ile punktów kurs z towarem odciąga klientów od AGROMAX-u (podpowiedź w oknie i rozliczenie w visited).
static func visit_points(data: Dictionary, lines: Dictionary, deal: bool) -> float:
	var V: Dictionary = data.agromax.visit
	var worth := 0.0
	for item in lines:
		worth += float(lines[item]) * (float(V.homemade) if str(Goods.trade_def(data, item).cat) == "homemade" else 1.0)
	return minf(float(V.max), float(V.base) + worth / float(V.zlPerPoint)) + (float(V.contractPart) if deal else 0.0)


## Kurs z towarem dojechał do wsi (z Region._arrive).
static func visited(data: Dictionary, farm: Dictionary, village: String, lines: Dictionary, total: float, deal: bool, events: Array) -> void:
	var A: Variant = of(farm)
	if A == null:
		return
	_win(data, farm, village, visit_points(data, lines, deal), events)
	if A.bus != null and A.bus.village == village and total + 1e-6 >= float(data.agromax.bus.minValue):
		A.bus = null
		A.stopped += 1.0
		_win(data, farm, village, float(data.agromax.bus.stop), events)
		events.append({"type": "agroBusEmpty", "farmId": farm.id, "village": village})


## Wyroby ze spiżarni (towar → ile), od tych, których jest najwięcej.
static func made_stock(data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for item in data.items:
		if J.truthy(data.items[item].get("made")) and data.agromax.immune.has(str(data.items[item].trade.cat)):
			var n := floorf(float(J.nz(farm.inventory.get(item), 0.0)))
			if n >= 1.0:
				out.append({"item": item, "n": n})
	J.sort(out, func(a: Dictionary, b: Dictionary) -> float: return b.n - a.n)
	return out


static func made_count(data: Dictionary, farm: Dictionary) -> float:
	var n := 0.0
	for e in made_stock(data, farm):
		n += e.n
	return n


## Zabiera n sztuk wyrobów na stół – po jednej, zawsze z największej kupki. Zwraca { towar: ile }.
static func _take_made(data: Dictionary, farm: Dictionary, n: float) -> Dictionary:
	var out := {}
	for i in int(n):
		var it: String = made_stock(data, farm)[0].item
		Storage.take_item(farm, it, 1.0)
		out[it] = float(J.nz(out.get(it), 0.0)) + 1.0
	return out


## Ile dni trzeba poczekać na następną degustację w tej wsi (0 = można).
static func tasting_wait(state: Dictionary, data: Dictionary, farm: Dictionary, village: String) -> float:
	var last: Variant = farm.region.agro.tasted.get(village)
	return 0.0 if last == null else maxf(0.0, float(last) + float(data.agromax.tasting.cooldown) - _day(state, data))


static func fest_wait(state: Dictionary, data: Dictionary, farm: Dictionary) -> float:
	var last: Variant = farm.region.agro.festDay
	return 0.0 if last == null else maxf(0.0, float(last) + float(data.agromax.fest.cooldown) - _day(state, data))


## Ile jeszcze dni wiszą plakaty we wsi (0 = nie wiszą).
static func posters_left(state: Dictionary, data: Dictionary, farm: Dictionary, village: String) -> float:
	return maxf(0.0, float(J.nz(farm.region.agro.posters.get(village), 0.0)) - _day(state, data) + 1.0)


static func cmd_tasting(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var A: Variant = of(farm)
	var v := str(cmd.get("village"))
	if A == null:
		return _fail("agroClosed")
	if not data.region.villages.has(v):
		return _fail("unknownVillage")
	if tasting_wait(state, data, farm, v) > 0.0:
		return _fail("agroWait")
	var T: Dictionary = data.agromax.tasting
	if made_count(data, farm) < float(T.pieces):
		return _fail("needMade")
	var events: Array = []
	var items := _take_made(data, farm, float(T.pieces))
	A.tasted[v] = _day(state, data)
	A.tastings += 1.0
	_win(data, farm, v, float(T.cut), events)
	Deals.add_trust(data, farm, v, float(T.trust), events)
	events.push_front({"type": "agroTasted", "farmId": farm.id, "village": v, "items": items, "auto": J.truthy(cmd.get("byMachine"))})
	return {"ok": true, "events": events}


static func cmd_posters(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var A: Variant = of(farm)
	var v := str(cmd.get("village"))
	if A == null:
		return _fail("agroClosed")
	if not data.region.villages.has(v):
		return _fail("unknownVillage")
	if posters_left(state, data, farm, v) > 0.0:
		return _fail("agroPosted")
	var P: Dictionary = data.agromax.posters
	if not Economy.can_spend(data, farm, float(P.cost)):
		return _fail("notEnoughCash")
	Economy.spend(farm, float(P.cost), "other")
	A.posters[v] = _day(state, data) + float(P.days) - 1.0
	return {"ok": true, "events": [{"type": "agroPosted", "farmId": farm.id, "village": v, "days": P.days}]}


static func cmd_fest(state: Dictionary, data: Dictionary, farm: Dictionary, _cmd: Dictionary) -> Dictionary:
	var A: Variant = of(farm)
	if A == null:
		return _fail("agroClosed")
	if fest_wait(state, data, farm) > 0.0:
		return _fail("agroWait")
	var F: Dictionary = data.agromax.fest
	if made_count(data, farm) < float(F.pieces):
		return _fail("needMade")
	if not Economy.can_spend(data, farm, float(F.cost)):
		return _fail("notEnoughCash")
	Economy.spend(farm, float(F.cost), "other")
	_take_made(data, farm, float(F.pieces))
	A.festDay = _day(state, data)
	A.fests += 1.0
	farm.reputation = clampf(float(farm.reputation) + float(F.rep), 0.0, 100.0)
	var events: Array = [{"type": "agroFest", "farmId": farm.id}]
	for v in data.region.order:
		_win(data, farm, v, float(F.cut), events)
		Deals.add_trust(data, farm, v, float(F.trust), events)
	return {"ok": true, "events": events}


static func cmd_watch(_state: Dictionary, _data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var A: Variant = of(farm)
	if A == null:
		return _fail("agroClosed")
	if cmd.has("keep"):
		if not J.is_number(cmd.keep) or not is_finite(float(cmd.keep)) or float(cmd.keep) < 0.0 or floorf(float(cmd.keep)) != float(cmd.keep):
			return _fail("badQty")
		A.watch.keep = float(cmd.keep)
	if cmd.has("on"):
		A.watch.on = J.truthy(cmd.on)
	return {"ok": true, "events": [{"type": "agroWatch", "farmId": farm.id, "on": A.watch.on}]}


## Wieś na degustację z automatu: tam, gdzie AGROMAX ma najwięcej klientów („” = dziś nie warto albo za mało wyrobów ponad zapas).
static func tasting_target(state: Dictionary, data: Dictionary, farm: Dictionary, keep: float) -> String:
	var best := ""
	if of(farm) == null or made_count(data, farm) < float(data.agromax.tasting.pieces) + keep:
		return best
	for v in data.region.order:
		if tasting_wait(state, data, farm, v) <= 0.0 and share(data, farm, v) >= float(data.agromax.watch.from) and (best == "" or share(data, farm, v) > share(data, farm, best)):
			best = v
	return best


## „Krysia pilnuje”: raz dziennie degustacja (z Automation.device_commands).
static func watch_commands(state: Dictionary, data: Dictionary, farm: Dictionary, mod: float, by: Dictionary) -> Array:
	var W: Dictionary = data.agromax.watch if data.has("agromax") else {}
	if W.is_empty() or mod != float(W.hour) * 60.0:
		return []
	var A: Variant = of(farm)
	if A == null or not J.truthy(A.watch.on):
		return []
	var best := tasting_target(state, data, farm, float(A.watch.keep))
	return [] if best == "" else [J.merged({"type": "agroTasting", "farmId": farm.id, "village": best}, by)]


# ---------- czas ----------

## Przewidywany przyrost klientów AGROMAX-u we wsi na dobę.
static func growth(state: Dictionary, data: Dictionary, farm: Dictionary, village: String) -> float:
	var D: Dictionary = data.agromax
	var g := float(D.growPerDay) * (1.0 - float(D.trustShield) * Deals.trust(farm, village) / 100.0)
	if posters_left(state, data, farm, village) > 0.0:
		g *= float(D.posters.factor)
	return Params.param(data, farm, "agroGrowth", g)


## Rodzaj towaru, za który gracz dostał we wsiach najwięcej („” = jeszcze nic nie sprzedaje).
static func _best_cat(data: Dictionary, farm: Dictionary) -> String:
	var sum := {}
	for key in farm.region.soldCats:
		var c := str(key).get_slice(":", 1)
		sum[c] = float(J.nz(sum.get(c), 0.0)) + float(farm.region.soldCats[key])
	var best := ""
	for p in data.agromax.promo.list:
		if sum.has(p.cat) and (best == "" or sum[p.cat] > sum[best]):
			best = p.cat
	return best


static func start_promo(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	var A: Dictionary = farm.region.agro
	var P: Dictionary = data.agromax.promo
	var all: Array = range(P.list.size())
	var mine := _best_cat(data, farm)
	var pool := all
	if SimRng.random(state.region) < float(P.mine) and mine != "":
		pool = all.filter(func(i: int) -> bool: return P.list[i].cat == mine)
	var i := int(SimRng.pick(state.region, pool))
	var day := _day(state, data)
	A.promo = {"i": float(i), "cat": P.list[i].cat, "from": day + 1.0, "until": day + float(P.days)}
	A.nextPromo = day + SimRng.random_int(state.region, P.every[0], P.every[1])
	events.append({"type": "agroPromo", "farmId": farm.id, "promo": A.promo.duplicate()})


## Autobus jedzie tam, gdzie najłatwiej: dużo klientów AGROMAX-u, mało zaufania do nas.
static func start_bus(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	var A: Dictionary = farm.region.agro
	var B: Dictionary = data.agromax.bus
	var best := ""
	var top := -INF
	for v in data.region.order:
		var w := share(data, farm, v) - Deals.trust(farm, v) * 0.5 + SimRng.random(state.region) * 30.0
		if w > top:
			top = w
			best = v
	var day := _day(state, data)
	A.bus = {"village": best, "until": day + float(B.days)}
	A.nextBus = day + SimRng.random_int(state.region, B.every[0], B.every[1])
	events.append({"type": "agroBus", "farmId": farm.id, "village": best, "until": A.bus.until})


## Fabuła czeka na autobus – niech na pewno przyjedzie.
static func ensure_bus(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	var A: Variant = of(farm)
	if A != null and A.bus == null:
		start_bus(state, data, farm, events)


## Co minutę (z rules.gd, po umowach). O północy przybywa klientów, o 6:00 zapowiedzi.
static func agro_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	if not state.get("region") is Dictionary or (mod != 0.0 and mod != 360.0):
		return
	var day := _day(state, data)
	for farm in state.farms:
		if not farm.get("region") is Dictionary or J.truthy(farm.get("bankrupt")):
			continue
		var A: Variant = of(farm)
		if A == null:
			# bez fabuły AGROMAX otwiera się sam, od ustalonego poziomu
			var S: Variant = farm.get("story")
			if mod == 360.0 and not (S is Dictionary and J.truthy(S.on)) and float(farm.level) >= float(data.agromax.openLevel):
				open_store(state, data, farm, events)
			continue
		if mod == 0.0:
			if A.promo != null and day > float(A.promo.until):
				A.promo = null
				events.append({"type": "agroPromoEnd", "farmId": farm.id})
			if A.bus != null and day > float(A.bus.until):
				var v: String = A.bus.village
				A.bus = null
				_change(data, farm, v, float(data.agromax.bus.gain), events)
				events.append({"type": "agroBusGone", "farmId": farm.id, "village": v})
			for v in data.region.order:
				_change(data, farm, v, growth(state, data, farm, v), events)
			continue
		if A.promo == null and day >= float(A.nextPromo):
			start_promo(state, data, farm, events)
		if A.bus == null and day >= float(A.nextBus):
			start_bus(state, data, farm, events)
