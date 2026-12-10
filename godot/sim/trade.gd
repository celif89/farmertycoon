class_name Trade
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/trade.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: animalsForSale(data, farm, item)
static func animals_for_sale(data: Dictionary, farm, item) -> Variant:
	push_error("TODO: Trade.animals_for_sale")
	return null

## JS: tradeIncomeCategory(data, item)
static func trade_income_category(data: Dictionary, item) -> Variant:
	push_error("TODO: Trade.trade_income_category")
	return null

## JS: stockOf(data, farm, item)
static func stock_of(data: Dictionary, farm, item) -> Variant:
	push_error("TODO: Trade.stock_of")
	return null

## JS: skupPrice(state, data, farm, item, animal = null)
static func skup_price(state: Dictionary, data: Dictionary, farm, item, animal = null) -> Variant:
	push_error("TODO: Trade.skup_price")
	return null

## JS: referencePrice(state, data, farm, item)
static func reference_price(state: Dictionary, data: Dictionary, farm, item) -> Variant:
	push_error("TODO: Trade.reference_price")
	return null

## JS: sellToSkup(state, data, farm, item, qty, { fee = 0, auto = false } = {})
static func sell_to_skup(state: Dictionary, data: Dictionary, farm, item, qty, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Trade.sell_to_skup")
	return null

## JS: listOnStall(state, data, farm, item, qty)
static func list_on_stall(state: Dictionary, data: Dictionary, farm, item, qty) -> Variant:
	push_error("TODO: Trade.list_on_stall")
	return null

## JS: settleMarketSale(state, data, farm, item, rec, events)
static func settle_market_sale(state: Dictionary, data: Dictionary, farm, item, rec, events) -> Variant:
	push_error("TODO: Trade.settle_market_sale")
	return null

## JS: autoSellByHelper(farm)
static func auto_sell_by_helper(farm) -> Variant:
	push_error("TODO: Trade.auto_sell_by_helper")
	return null

## JS: autoSellTick(state, data, events, mod)
static func auto_sell_tick(state: Dictionary, data: Dictionary, events, mod) -> Variant:
	push_error("TODO: Trade.auto_sell_tick")
	return null

## JS: tradeRows(state, data, farm)
static func trade_rows(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Trade.trade_rows")
	return null

## JS: export const tradeHandlers = { skupSell, marketList, marketSetPrice, marketWithdraw, setAutoSell }
static func handlers() -> Dictionary:
	return {}
