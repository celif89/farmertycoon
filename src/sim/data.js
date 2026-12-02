// Dane gry (JSON) zebrane w jednym miejscu.
// Symulacja dostaje dane jako parametr – dzięki temu testy mogą podać własne liczby.
import balance from '../data/balance.json' with { type: 'json' };
import items from '../data/items.json' with { type: 'json' };
import animals from '../data/animals.json' with { type: 'json' };
import buildings from '../data/buildings.json' with { type: 'json' };
import villages from '../data/villages.json' with { type: 'json' };

export const gameData = Object.freeze({ balance, items, animals, buildings, villages });

/** Głęboka kopia danych – przydatne w testach, gdy chcemy coś podmienić. */
export function cloneData(data = gameData) {
  return JSON.parse(JSON.stringify(data));
}
