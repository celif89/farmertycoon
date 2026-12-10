class_name Commands
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/commands.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: applyCommand(state, data, command)
static func apply_command(state: Dictionary, data: Dictionary, command) -> Variant:
	push_error("TODO: Commands.apply_command")
	return null

## JS: export const commandHandlers = { collectEggs, fillFeeder, refillWater, cleanCoop, sell, buy, buyHen, buyRooster, sellAnimal, moveAnimal, buyUpgrade, candleEggs, setForHatching, upgradeCoop, buildCoop, buyPlot, placeBid, acceptOrder, fulfillOrder, collectorTrade, learnSkill, buyRung, payDebt, eventChoice, setDifficulty }
static func handlers() -> Dictionary:
	return {}
