class_name Market
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/market.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createMarketState(data)
static func create_market_state(data: Dictionary) -> Variant:
	push_error("TODO: Market.create_market_state")
	return null

## JS: freshMarketItem(data, id)
static func fresh_market_item(data: Dictionary, id) -> Variant:
	push_error("TODO: Market.fresh_market_item")
	return null

## JS: seasonalPriceFactor(data, minute, item = 'egg')
static func seasonal_price_factor(data: Dictionary, minute, item = "egg") -> Variant:
	push_error("TODO: Market.seasonal_price_factor")
	return null

## JS: seasonalDemandFactor(data, minute)
static func seasonal_demand_factor(data: Dictionary, minute) -> Variant:
	push_error("TODO: Market.seasonal_demand_factor")
	return null

## JS: marketPrice(state, data, item, minute = state.time.minute)
static func market_price(state: Dictionary, data: Dictionary, item, minute = null) -> Variant:
	push_error("TODO: Market.market_price")
	return null

## JS: isMarketDay(state, data, day = dayOf(state.time.minute, data))
static func is_market_day(state: Dictionary, data: Dictionary, day = null) -> Variant:
	push_error("TODO: Market.is_market_day")
	return null

## JS: marketHours(state, data, day = dayOf(state.time.minute, data))
static func market_hours(state: Dictionary, data: Dictionary, day = null) -> Variant:
	push_error("TODO: Market.market_hours")
	return null

## JS: isMarketOpen(state)
static func is_market_open(state: Dictionary) -> Variant:
	push_error("TODO: Market.is_market_open")
	return null

## JS: nextMarketDay(state, data)
static func next_market_day(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Market.next_market_day")
	return null

## JS: forecastPrice(state, data, item)
static func forecast_price(state: Dictionary, data: Dictionary, item) -> Variant:
	push_error("TODO: Market.forecast_price")
	return null

## JS: shopEggRoom(state, data, farm)
static func shop_egg_room(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Market.shop_egg_room")
	return null

## JS: shopFarmLimit(data, farm)
static func shop_farm_limit(data: Dictionary, farm) -> Variant:
	push_error("TODO: Market.shop_farm_limit")
	return null

## JS: recordShopEggs(state, farm, qty)
static func record_shop_eggs(state: Dictionary, farm, qty) -> Variant:
	push_error("TODO: Market.record_shop_eggs")
	return null

## JS: marketMidnight(state, data)
static func market_midnight(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Market.market_midnight")
	return null

## JS: marketClock(state, data, events, hooks = {})
static func market_clock(state: Dictionary, data: Dictionary, events, hooks = {}) -> Variant:
	push_error("TODO: Market.market_clock")
	return null

## JS: returnStall(farm, events = [], item = null)
static func return_stall(farm, events = [], item = null) -> Variant:
	push_error("TODO: Market.return_stall")
	return null

## JS: stallAsk(state, data, farm, item = 'egg')
static func stall_ask(state: Dictionary, data: Dictionary, farm, item = "egg") -> Variant:
	push_error("TODO: Market.stall_ask")
	return null

## JS: marketTick(state, data, events, onSale)
static func market_tick(state: Dictionary, data: Dictionary, events, on_sale) -> Variant:
	push_error("TODO: Market.market_tick")
	return null
