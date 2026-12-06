// Dane gry (JSON) zebrane w jednym miejscu.
// Symulacja dostaje dane jako parametr – dzięki temu testy mogą podać własne liczby.
import balance from '../data/balance.json' with { type: 'json' };
import items from '../data/items.json' with { type: 'json' };
import animals from '../data/animals.json' with { type: 'json' };
import buildings from '../data/buildings.json' with { type: 'json' };
import villages from '../data/villages.json' with { type: 'json' };
import map from '../data/map.json' with { type: 'json' };
import progression from '../data/progression.json' with { type: 'json' };
import skills from '../data/skills.json' with { type: 'json' };
import difficulty from '../data/difficulty.json' with { type: 'json' };
import events from '../data/events.json' with { type: 'json' };
import ai from '../data/ai.json' with { type: 'json' };
import breeds from '../data/breeds.json' with { type: 'json' };
import orders from '../data/orders.json' with { type: 'json' };
import stats from '../data/stats.json' with { type: 'json' };
import crops from '../data/crops.json' with { type: 'json' };
import weather from '../data/weather.json' with { type: 'json' };
import livestock from '../data/livestock.json' with { type: 'json' };
import machines from '../data/machines.json' with { type: 'json' };
import town from '../data/town.json' with { type: 'json' };
import development from '../data/development.json' with { type: 'json' };
import rabbits from '../data/rabbits.json' with { type: 'json' };
import bees from '../data/bees.json' with { type: 'json' };
import orchard from '../data/orchard.json' with { type: 'json' };
import starts from '../data/starts.json' with { type: 'json' };
import worldgen from '../data/worldgen.json' with { type: 'json' };
import scenarios from '../data/scenarios.json' with { type: 'json' };
import automation from '../data/automation.json' with { type: 'json' };

export const gameData = Object.freeze({ balance, items, animals, buildings, villages, map, progression, skills, difficulty, events, ai, breeds, orders, stats, crops, weather, livestock, machines, town, development, rabbits, bees, orchard, starts, worldgen, scenarios, automation });

/** Głęboka kopia danych – przydatne w testach, gdy chcemy coś podmienić. */
export function cloneData(data = gameData) {
  return JSON.parse(JSON.stringify(data));
}
