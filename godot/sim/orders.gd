class_name Orders
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/orders.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const PRODUCE_ITEMS = null # TODO: export const PRODUCE_ITEMS

const LIVESTOCK_ORDER_ITEMS = null # TODO: export const LIVESTOCK_ORDER_ITEMS

## JS: createOrder(state, data, t)
static func create_order(state: Dictionary, data: Dictionary, t) -> Variant:
	push_error("TODO: Orders.create_order")
	return null

## JS: ordersTick(state, data, events, mod)
static func orders_tick(state: Dictionary, data: Dictionary, events, mod) -> Variant:
	push_error("TODO: Orders.orders_tick")
	return null

## JS: animalsForOrder(data, farm, order)
static func animals_for_order(data: Dictionary, farm, order) -> Variant:
	push_error("TODO: Orders.animals_for_order")
	return null

## JS: canFulfill(data, farm, order)
static func can_fulfill(data: Dictionary, farm, order) -> Variant:
	push_error("TODO: Orders.can_fulfill")
	return null

## JS: takeProduce(farm, item, qty)
static func take_produce(farm, item, qty) -> Variant:
	push_error("TODO: Orders.take_produce")
	return null

## JS: canDoService(farm, order)
static func can_do_service(farm, order) -> Variant:
	push_error("TODO: Orders.can_do_service")
	return null

## JS: completeOrder(state, data, farm, o, events)
static func complete_order(state: Dictionary, data: Dictionary, farm, o, events) -> Variant:
	push_error("TODO: Orders.complete_order")
	return null

## JS: serviceTaskDone(state, data, farm, orderId, events)
static func service_task_done(state: Dictionary, data: Dictionary, farm, order_id, events) -> Variant:
	push_error("TODO: Orders.service_task_done")
	return null
