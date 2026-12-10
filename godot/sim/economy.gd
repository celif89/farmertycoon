class_name Economy
extends RefCounted
## Ekonomia: ceny i pieniądze – odpowiednik src/sim/economy.js.
## WAŻNE: każda cena w grze przechodzi przez get_price().


## Zaokrąglenie kwot do groszy (unikamy błędów typu 0.1 + 0.2).
static func round_money(value: float) -> float:
	return J.round(value * 100.0) / 100.0


## Cena towaru w danym miejscu.
## place_id: "shop" (sklep „U Krysi”) albo "market" (targ); item: np. "egg", "feed", "hen"...
## farm_id: gospodarstwo, dla którego liczymy cenę (umiejętności, np. „Targowy spryt”)
## side: "sell" – gospodarstwo sprzedaje, "buy" – kupuje. Domyślnie zgadujemy po towarze.
static func get_price(state: Dictionary, data: Dictionary, place_id: Variant = null, item: Variant = null, farm_id: Variant = null, side: Variant = null) -> float:
	var farm: Variant = SimState.find_farm(state, farm_id) if J.truthy(farm_id) else null
	if place_id == "shop":
		var shop: Dictionary = data.balance.shop
		var s: Variant = side
		if s == null:
			s = "sell" if shop.buys.has(item) and not shop.sells.has(item) else "buy"
		var table: Dictionary = shop.buys if s == "sell" else shop.sells
		if not table.has(item):
			push_error("Sklep nie %s: %s" % ["skupuje" if s == "sell" else "sprzedaje", item])
			return 0.0
		return table[item]
	if place_id == "market":
		if not J.truthy(Goods.market_def(data, item)):
			push_error("Na targu nie ma: %s" % item)
			return 0.0
		return round_money(Params.param(data, farm, "marketPrice", Market.market_price(state, data, item)))
	push_error("Nieznane miejsce: %s" % place_id)
	return 0.0


## Cena budowy / rozbudowy z uwzględnieniem umiejętności „Złota rączka”.
static func build_price(data: Dictionary, farm: Variant, base_cost: float) -> float:
	return round_money(Params.param(data, farm, "buildCost", base_cost))


static func add_cash(farm: Dictionary, amount: float) -> void:
	farm.cash = round_money(farm.cash + amount)


## Czy gospodarstwo może wydać kwotę. credit = zakup „na zeszyt” (np. pasza u Krysi).
static func can_spend(data: Dictionary, farm: Dictionary, amount: float, opts: Dictionary = {}) -> bool:
	var credit: bool = J.truthy(opts.get("credit", false))
	var floor_v: float = data.balance.shop.creditLimit if credit else 0.0
	return farm.cash - amount + 1e-9 >= floor_v


static func _book(farm: Dictionary, kind: String, category: String, amount: float) -> void:
	# JS: const t = (farm.stats[kind] ??= {});
	if farm.stats.get(kind) == null:
		farm.stats[kind] = {}
	var t: Dictionary = farm.stats[kind]
	t[category] = round_money(J.nz(t.get(category), 0.0) + amount)


## Wydatek z księgowaniem w statystykach.
## category: feed | animals | build | upgrades | vet | helper | land | power | care | other (stats.json)
static func spend(farm: Dictionary, amount: float, category: String = "other") -> void:
	add_cash(farm, -amount)
	farm.stats.moneySpent = round_money(farm.stats.moneySpent + amount)
	_book(farm, "expense", category, amount)


## Przychód z księgowaniem w statystykach.
## category: eggs | animals | orders | prizes | other
static func earn(farm: Dictionary, amount: float, category: String = "other") -> void:
	add_cash(farm, amount)
	farm.stats.moneyEarned = round_money(farm.stats.moneyEarned + amount)
	_book(farm, "income", category, amount)
