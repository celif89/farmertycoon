class_name Land
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/land.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createLandState()
static func create_land_state() -> Variant:
	push_error("TODO: Land.create_land_state")
	return null

## JS: plotDef(data, plotId)
static func plot_def(data: Dictionary, plot_id) -> Variant:
	push_error("TODO: Land.plot_def")
	return null

## JS: plotArea(data, plotId)
static func plot_area(data: Dictionary, plot_id) -> Variant:
	push_error("TODO: Land.plot_area")
	return null

## JS: plotPrice(data, plotId)
static func plot_price(data: Dictionary, plot_id) -> Variant:
	push_error("TODO: Land.plot_price")
	return null

## JS: plotOwner(state, plotId)
static func plot_owner(state: Dictionary, plot_id) -> Variant:
	push_error("TODO: Land.plot_owner")
	return null

## JS: farmPlots(state, farm)
static func farm_plots(state: Dictionary, farm) -> Variant:
	push_error("TODO: Land.farm_plots")
	return null

## JS: plotsForSale(state, data)
static func plots_for_sale(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Land.plots_for_sale")
	return null

## JS: rotatePoint(dx, dz, rot)
static func rotate_point(dx, dz, rot) -> Variant:
	push_error("TODO: Land.rotate_point")
	return null

## JS: rotateRect(rect, x, z, rot)
static func rotate_rect(rect, x, z, rot) -> Variant:
	push_error("TODO: Land.rotate_rect")
	return null

## JS: coopFootprint(data, level, x, z, rot)
static func coop_footprint(data: Dictionary, level, x, z, rot) -> Variant:
	push_error("TODO: Land.coop_footprint")
	return null

## JS: kindFootprint(data, kind, level, x, z, rot)
static func kind_footprint(data: Dictionary, kind, level, x, z, rot) -> Variant:
	push_error("TODO: Land.kind_footprint")
	return null

## JS: occupiedRects(state, data, plotId, ignoreId = null)
static func occupied_rects(state: Dictionary, data: Dictionary, plot_id = null, ignore_id = null) -> Variant:
	push_error("TODO: Land.occupied_rects")
	return null

## JS: canPlace(state, data, farm, { plotId, x, z, rot = 0, level = 1, ignoreCoopId = null, ignoreId = null, kind = 'coop' })
static func can_place(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: Land.can_place")
	return null

## JS: findGardenSpot(state, data, farm)
static func find_garden_spot(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Land.find_garden_spot")
	return null

## JS: findFreeSpot(state, data, farm, level = 1, kind = 'coop', { plots = null } = {})
static func find_free_spot(state: Dictionary, data: Dictionary, farm, level = 1.0, kind = "coop", opts: Dictionary = {}) -> Variant:
	push_error("TODO: Land.find_free_spot")
	return null

## JS: auctionMinBid(state, data)
static func auction_min_bid(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Land.auction_min_bid")
	return null

## JS: landMidnight(state, data, events)
static func land_midnight(state: Dictionary, data: Dictionary, events) -> Variant:
	push_error("TODO: Land.land_midnight")
	return null

## JS: landMinute(state, data, events, pay)
static func land_minute(state: Dictionary, data: Dictionary, events, pay) -> Variant:
	push_error("TODO: Land.land_minute")
	return null
