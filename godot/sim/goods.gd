class_name Goods
extends RefCounted
## Katalog towarów (etap 5.1) – odpowiednik src/sim/goods.js.
## Jedno miejsce, z którego handel wie, co można sprzedać, gdzie i za ile.
## Dane: items.json → trade { cat, skup, market, skupPrice, skupRef, animal } (opis w balance.json → trade._opis).
## Moduł bez zależności – korzystają z niego rynek (market.gd), handel (trade.gd), boty i interfejs.


## Definicja handlowa towaru albo null.
static func trade_def(data: Dictionary, item) -> Variant:
	var it: Variant = data.items.get(item) if item != null else null
	if it == null:
		return null
	return it.get("trade")


## Parametry ceny na targu (basePrice, demand, dropPerUnit, …) albo null – towar spoza targu.
static func market_def(data: Dictionary, item) -> Variant:
	var t: Variant = trade_def(data, item)
	if t == null:
		return null
	return t.get("market")


# pamięć podręczna list (JS: WeakMap po data.items)
static var _cache_items: Variant = null
static var _cache: Dictionary = {}


static func _lists(data: Dictionary) -> Dictionary:
	if _cache_items == null or not is_same(_cache_items, data.items):
		var all: Array = []
		for id in J.keys(data.items):
			if J.truthy(data.items[id].get("trade")):
				all.append(id)
		var market: Array = []
		for id in all:
			if J.truthy(data.items[id].trade.get("market")):
				market.append(id)
		_cache = {"all": all, "market": market}
		_cache_items = data.items
	return _cache


## Wszystkie towary, które da się sprzedać (skup bierze każdy z nich).
static func trade_goods(data: Dictionary) -> Array:
	return _lists(data).all


## Towary z targu (dynamiczna cena, stragan, historia 14 dni).
static func market_goods(data: Dictionary) -> Array:
	return _lists(data).market


## Zwierzę jako towar: 'rabbit' | 'chick' | 'hen' | 'rooster' | 'piglet' | 'pig' | 'cow' | 'calf' albo null.
static func animal_good(data: Dictionary, item) -> Variant:
	var t: Variant = trade_def(data, item)
	if t == null:
		return null
	return t.get("animal")


## Pusty stragan (etap 5.1: każdy towar ma swoją ilość i swoją cenę; zwierzęta – lista id).
static func empty_stall() -> Dictionary:
	return {"goods": {}, "prices": {}, "animals": {}}


## Ile sztuk towaru leży na straganie gospodarstwa.
static func stall_qty(farm, item) -> float:
	var s: Variant = farm.get("stall")
	if s == null:
		return 0.0
	var n := 0.0
	var animals: Variant = s.get("animals")
	if animals != null and animals.get(item) != null:
		n += float(animals[item].size())
	var goods: Variant = s.get("goods")
	var g: Variant = goods.get(item) if goods != null else null
	return n + (g if g != null else 0.0)


## Łącznie na straganie (wszystkie towary).
static func stall_total(farm) -> float:
	var s: Variant = farm.get("stall")
	if s == null:
		return 0.0
	var n := 0.0
	for v in J.values(J.nz(s.get("goods"), {})):
		n += v
	for v in J.values(J.nz(s.get("animals"), {})):
		n += float(v.size())
	return n


## Cena ustawiona przez gracza (null = rynkowa).
static func stall_price_of(farm, item) -> Variant:
	var s: Variant = farm.get("stall")
	if s == null:
		return null
	var prices: Variant = s.get("prices")
	if prices == null:
		return null
	return prices.get(item)
