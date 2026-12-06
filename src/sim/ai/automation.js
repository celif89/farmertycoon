// Boty i gracz-bot (etap 5.1): obchód gospodarza zamiast pojedynczych kliknięć oraz zakup sprzętu
// automatyzującego, gdy jest odblokowany i stać ich na niego z zapasem. Te same polecenia co gracz.
import { isUnlocked } from '../progression.js';
import { workPlaces, devicesFor, hasDevice, needsRound } from '../automation.js';
import { beastsIn } from '../farming/livestock.js';
import { rabbitsIn } from '../branches/rabbits.js';

/** Czy bot korzysta z obchodu (odblokowany i profil nie zabrania). */
export function canRound(data, farm, p) {
  return p.useRound !== false && isUnlocked(data, farm, data.automation.round.unlock);
}

/**
 * Obchód (jedno polecenie farmRound) – tylko gdy coś wymaga uwagi (needsRound), jak gracz reagujący na ikony „!”.
 * Zwraca true, gdy bot ma obchód (zrobiony albo niepotrzebny) – wtedy nie klika pojedynczych czynności.
 */
export function aiRound(state, data, farm, exec, p) {
  if (!canRound(data, farm, p)) return false;
  if (needsRound(state, data, farm)) exec({ type: 'farmRound', farmId: farm.id });
  return true;
}

// kolejność: najpierw to, co oszczędza najwięcej codziennej roboty
const TASK_ORDER = ['milk', 'water', 'eggs', 'feed', 'clean', 'weed', 'feedBees', 'swarm'];

/** Raz dziennie: co najwyżej jedno urządzenie, gdy gotówka > koszt × automationCashFactor + bufor. */
export function aiBuyDevices(data, farm, exec, free, p) {
  if (p.automation === false) return;
  const factor = p.automationCashFactor ?? 4;
  const options = [];
  for (const place of workPlaces(data, farm)) {
    const o = place.obj;
    const busy = place.kind === 'coop' ? farm.animals.some((a) => a.coopId === o.id)
      : o ? (place.kind === 'hutch' ? rabbitsIn(farm, o.id) : beastsIn(farm, o.id)).length > 0
        : true;
    if (!busy) continue;
    for (const [id, def] of devicesFor(data, place.kind)) {
      if (hasDevice(farm, o ?? place.id, id) || !isUnlocked(data, farm, def.unlock)) continue;
      if (place.kind === 'field' && (farm.beds ?? []).filter((b) => !b.garden).length < 4) continue;
      options.push({ place, id, def, rank: TASK_ORDER.indexOf(def.task) });
    }
  }
  options.sort((a, b) => a.rank - b.rank || a.def.cost - b.def.cost);
  const pick = options.find((x) => free() > x.def.cost * factor);
  if (pick) exec({ type: 'buyDevice', farmId: farm.id, placeId: pick.place.id, device: pick.id });
}
