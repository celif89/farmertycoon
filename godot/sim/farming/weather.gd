class_name Weather
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/weather.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createWeatherState()
static func create_weather_state() -> Variant:
	push_error("TODO: Weather.create_weather_state")
	return null

## JS: ensureWeather(state, data)
static func ensure_weather(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Weather.ensure_weather")
	return null

## JS: weatherMidnight(state, data, events)
static func weather_midnight(state: Dictionary, data: Dictionary, events) -> Variant:
	push_error("TODO: Weather.weather_midnight")
	return null

## JS: todayWeather(state)
static func today_weather(state: Dictionary) -> Variant:
	push_error("TODO: Weather.today_weather")
	return null

## JS: weatherDef(data, type)
static func weather_def(data: Dictionary, type) -> Variant:
	push_error("TODO: Weather.weather_def")
	return null

## JS: forecastAccuracy(data, farm, k)
static func forecast_accuracy(data: Dictionary, farm, k) -> Variant:
	push_error("TODO: Weather.forecast_accuracy")
	return null

## JS: forecastFor(state, data, farm)
static func forecast_for(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Weather.forecast_for")
	return null

## JS: isRainy(data, type)
static func is_rainy(data: Dictionary, type) -> Variant:
	push_error("TODO: Weather.is_rainy")
	return null
