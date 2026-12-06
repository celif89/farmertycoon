// Etap 5 w świecie 3D: podpowiedzi (dymki po najechaniu/przytrzymaniu) i reakcje UI na zdarzenia symulacji
// z nowych gałęzi (ogródek, króliki, świnka, pasieka, sad, stoisko). main.js woła tylko branchTooltip i branchEvent.
import { zl, ERRORS } from './texts.js';
import { itemLabel } from './farmText.js';
import { featureInfo } from './branchText.js';
import { houseName } from './panels/barn.js';
import {
  findBed, cropDef, bedPhase, isReady, findBuilding, buildingDef, rabbitsIn, findTree, treeKind, isRipe, isBlooming,
  calendarOf, hiveHoney, ruinRepairPrice,
} from '../sim/index.js';

const NEW_KINDS = new Set(['hutch', 'pigPen', 'hive', 'beePavilion', 'greenhouse', 'roadStand']);
const tip = (t) => `<div class="tip">${t}</div>`;

/**
 * Dymek dla obiektów etapu 5. Zwraca HTML, null (nic nie pokazuj) albo undefined (nie nasz obiekt – obsłuży main.js).
 */
export function branchTooltip(game, pick) {
  const state = game.sim.state;
  const data = game.data;
  const farm = pick.farmId ? game.sim.farm(pick.farmId) : null;
  const mine = pick.farmId === game.playerId;
  const who = farm && !mine ? `: ${farm.owner}` : '';
  switch (pick.type) {
    case 'bed': {
      const bed = findBed(farm, pick.id);
      if (!bed?.garden) return undefined;
      const c = bed.crop ? cropDef(data, bed.crop) : null;
      const phase = ['kiełki', 'młode', 'dojrzewa', 'gotowe do zbioru!'][bedPhase(data, bed)] ?? '';
      const what = c ? `${c.icon} ${c.name} – ${phase}${isReady(bed) ? '' : ` (${Math.round(bed.growth * 100)}%)`}` : bed.soil === 'plowed' ? 'Przekopana – można siać' : 'Pusta – trzeba przekopać';
      return `<b>🥕 Grządka${bed.cover ? ' w szklarni' : ''}${who}</b><br>${what}${mine ? `<br>💧 ${Math.round(bed.moisture * 100)}% · 🌿 chwasty ${Math.round(bed.weeds * 100)}%${tip('Kliknij – ogródek')}` : ''}`;
    }
    case 'building': {
      const b = findBuilding(farm, pick.id);
      if (!b || !NEW_KINDS.has(b.type)) return undefined;
      const D = data.buildings[b.type];
      const def = buildingDef(data, b);
      let info = '';
      if (D.species === 'rabbit') info = `Królików: ${rabbitsIn(farm, b.id).length}/${def.capacity}${mine ? ` · siano ${Math.round(b.trough)} · woda ${Math.round(b.water * 100)}%` : ''}`;
      else if (D.species === 'pig') info = `Świnki: ${(farm.livestock ?? []).filter((a) => a.buildingId === b.id).length}/${def.capacity}${mine && farm.scraps?.buckets ? `<br>🪣 Resztki u sąsiadów: ${farm.scraps.buckets}` : ''}`;
      else if (D.colonies) {
        const hives = (farm.hives ?? []).filter((h) => h.buildingId === b.id);
        const honey = hives.reduce((s, h) => s + hiveHoney(h), 0);
        info = `Rodzin: ${hives.length}/${D.colonies}${mine ? ` · miodu w ulach ok. ${Math.round(honey * 10) / 10} kg` : ''}`;
      } else if (b.type === 'greenhouse') info = 'Grządki pod folią – szybciej rosną, nie marzną, nie ma ślimaków.';
      else if (b.type === 'roadStand') info = mine ? `Na ladzie: ${Object.values(farm.stand?.items ?? {}).reduce((s, q) => s + q, 0)} szt. · utarg ${zl(farm.stand?.earned ?? 0)}` : 'Przechodnie kupują tu jajka, warzywa i miód.';
      return `<b>${D.icon ?? ''} ${def.name ?? D.name}${who}</b><br>${info}${mine ? tip('Kliknij, aby otworzyć') : ''}`;
    }
    case 'tree': {
      const t = findTree(farm, pick.id);
      if (!t) return null;
      const K = treeKind(data, t.kind);
      const season = calendarOf(state.time.minute, data).season.id;
      const st = isRipe(t) ? `🧺 dojrzałe – ok. ${Math.round(t.fruit)} kg` : t.fruit > 0 ? `owoce dojrzewają (${Math.round(t.ripe * 100)}%)` : isBlooming(data, t, season) ? '🌸 kwitnie' : t.age < (K?.matureDays ?? 0) ? '🌱 młode drzewko' : '';
      return `<b>${K?.icon ?? '🌳'} ${K?.name ?? 'Drzewo'}${t.old ? ' (stare)' : ''}${who}</b>${st ? `<br>${st}` : ''}${mine ? tip('Kliknij – sad') : ''}`;
    }
    case 'feature': {
      const f = (farm?.features ?? []).find((x) => x.id === pick.id);
      const info = featureInfo(data, f?.type ?? pick.kind);
      const extra = f?.type === 'ruinedBarn' && mine ? `<br>Remont: ${zl(ruinRepairPrice(data, f))}` : '';
      return `<b>${info.icon} ${info.name.charAt(0).toUpperCase() + info.name.slice(1)}${who}</b><br>${info.desc}${extra}${mine ? tip('Kliknij, aby zobaczyć') : ''}`;
    }
    case 'scraps': {
      const n = (farm?.scraps?.houses ?? []).filter((h) => h === pick.houseId).length || 1;
      return `<b>🪣 Resztki dla świnki</b><br>${houseName(state, pick.houseId)}: ${n} ${n === 1 ? 'wiadro' : 'wiadra'}${mine ? tip('Kliknij – zabierz do koryta') : ''}`;
    }
    case 'swarm':
      return `<b>🐝 Rój na drzewie!</b><br>${mine ? `Złap go do wolnego ula, zanim odleci.${tip('Kliknij – łap rój')}` : `Rój z pasieki${who}.`}`;
    case 'beast': {
      const a = farm?.livestock.find((x) => x.id === pick.id);
      if (!a || a.species !== 'rabbit') return undefined;
      const role = { doe: 'samica', buck: 'samiec', kit: 'młode' }[a.role] ?? '';
      return `<b>🐇 ${a.name}</b> <span class="tip">(${role}${who ? ` · ${farm.owner}` : ''})</span>${a.escaped ? '<br>🏃 Uciekł! Kliknij, żeby złapać.' : ''}${a.sickUntil > state.time.minute ? '<br>🤒 chory' : ''}${mine ? tip('Kliknij – klatki') : ''}`;
    }
    default:
      return undefined;
  }
}

/** Zdarzenia etapu 5 → dymki i okna (tylko gracza albo całej wsi). */
export function branchEvent(game, e) {
  const mine = e.farmId === game.playerId;
  const data = game.data;
  const T = game.toasts;
  // wynik konkursu miodów obsługuje main.js (ten sam kształt co inne konkursy: title, icon, winnerFarmId, playerEntered)
  if (!mine) return;
  switch (e.type) {
    case 'swarm':
      game.attention?.('rój uciekł z ula!');
      T.show('🐝 Rój wyleciał z ula i siadł na drzewie! Stuknij go albo złap w oknie pasieki, zanim odleci.', 'warn', 7000);
      break;
    case 'swarmLost':
      T.show('🐝 Rój odleciał do lasu. Następnym razem przeglądaj ule częściej wiosną.', 'warn', 5000);
      break;
    case 'beesSick':
      T.show('🤒 Pszczoły w jednym z uli chorują – lecz je w oknie pasieki.', 'warn', 5000);
      break;
    case 'beesHungry':
      T.show('🍯 Pszczołom kończą się zapasy – dokarm syropem.', 'warn', 5000);
      break;
    case 'beesMice':
      T.show('🐭 Mysz w ulu! Zwężony wylotek by ją zatrzymał.', 'warn', 4500);
      break;
    case 'beeWaterEmpty':
      T.show('💧 Poidło dla pszczół jest puste – dolej wody (okno pasieki).', 'warn', 4500);
      break;
    case 'colonyDied':
      game.attention?.('rodzina pszczela zginęła');
      T.show(e.reason === 'winter' ? '🥶 Jedna rodzina pszczela nie przetrwała zimy. Jesienią dokarmiaj słabe ule.' : '🐝 Słaba rodzina pszczela wymarła.', 'error', 6000);
      break;
    case 'beesWintered':
      T.show(`🌸 Wiosna! Przezimowało ${e.hives} ${e.hives === 1 ? 'rodzina' : 'rodzin'} pszczół.`, 'good', 5000);
      break;
    case 'hiveInspected':
      T.show(`🔍 Przegląd ula: miodu ok. ${e.honeyKg} kg, siła ${Math.round(e.strength * 100)}%${e.sick ? ', chore pszczoły!' : ''}${e.swarmRisk ? ', silna rodzina – może się wyroić' : ''}.`, e.sick ? 'warn' : 'info', 4500);
      break;
    case 'colonyBought':
      T.show(`🐝 Nowa rodzina pszczela w ulu (${zl(e.price)}).`, 'good', 3500);
      break;
    case 'queenReplaced':
      T.show(`👑 Nowa matka w ulu: ${data.breeds.queens?.[e.breed]?.name ?? e.breed}${e.isNew ? ' – nowość w Księdze!' : ''}.`, 'good', 4000);
      break;
    case 'beesTreated':
      T.show(`💉 Wyleczono ${e.count} ${e.count === 1 ? 'ul' : 'ule'} (${zl(e.price)}).`, 'good', 3000);
      break;
    case 'beesFed':
      T.show(`🧴 Dokarmiono pszczoły: ${e.portions} ${e.portions === 1 ? 'porcja' : 'porcje'} syropu.`, 'good', 2500);
      break;
    case 'kitsBorn':
      T.show(`🐇 ${e.motherName} ma ${e.count} młodych!${e.rare ? ' Jedno ma rzadkie umaszczenie!' : ''}`, 'good', 5000);
      if (e.isNew) T.show('📖 Nowa rasa królika w Księdze!', 'good', 4000);
      break;
    case 'rabbitDied':
      T.show(`😢 ${e.name} nie żyje (${{ hunger: 'z głodu – pilnuj siana', age: 'ze starości', disease: 'choroba' }[e.reason] ?? e.reason}).`, 'warn', 5000);
      break;
    case 'rabbitBought':
      T.show(`🐇 Nowy królik: ${e.name} (${zl(e.price)}).`, 'good', 3000);
      break;
    case 'rabbitsSold':
      T.show(`💰 Sprzedano ${e.qty} ${e.qty === 1 ? 'królika' : 'króliki'} za ${zl(e.total)}.`, 'good', 3500);
      break;
    case 'rabbitCaught':
      T.show(`🐇 ${e.name ?? 'Królik'} wrócił do klatki.`, 'good', 3000);
      break;
    case 'scrapsReady':
      T.show(`🪣 Sąsiedzi wystawili resztki dla świnki: ${e.buckets} ${e.buckets === 1 ? 'wiadro' : 'wiadra'}. Stuknij wiadra przy płotach albo zagrodę świnki.`, 'info', 5000);
      break;
    case 'scrapsGone':
      if (e.buckets > 0) T.show('🪣 Resztki od sąsiadów się zmarnowały – nikt ich nie odebrał.', 'warn', 4000);
      break;
    case 'standSale':
      T.show(`🧺 Przechodzień kupił na stoisku: ${itemLabel(data, e.item)} ×${e.qty} (${zl(e.total)}).`, 'good', 2500);
      break;
    case 'slugs':
      T.show(`🐌 Po deszczu ślimaki zjadły część grządek (${e.beds.length}). Granulat chroni przez kilka dni.`, 'warn', 5000);
      break;
    case 'fruitRipe':
      T.show(`${treeKind(data, e.kind)?.icon ?? '🍎'} Owoce dojrzały – zbierz je w sadzie, zanim spadną!`, 'info', 4500);
      break;
    case 'treePlanted':
    case 'treesPruned':
    case 'fruitPicked':
      break;
    // ---- etap 5.1: pojemność, rozród, tymczasowy kojec ----
    case 'breedingPaused': {
      const b = game.player.buildings?.find((x) => x.id === e.buildingId);
      T.show(`🚫 ${data.buildings[b?.type ?? e.kind]?.name ?? 'Zagroda'} pełna – rozród wstrzymany. Sprzedaj młode, rozbuduj albo dostaw budynek.`, 'warn', 6000);
      break;
    }
    case 'youngNoRoom':
      T.show(e.species === 'hen'
        ? `🐣 Kurnik pełny – ${e.lost} ${e.lost === 1 ? 'jajko się nie wykluło' : 'jajek się nie wykluło'}. Zrób miejsce przed wylęgiem.`
        : `🍼 ${e.motherName ?? 'Samica'} urodziła mniej młodych – zabrakło miejsca (${e.lost}).`, 'warn', 5000);
      break;
    case 'placeCrowded': {
      const b = game.player.buildings?.find((x) => x.id === e.placeId);
      T.show(`😣 Ciasno: ${data.buildings[b?.type]?.name ?? 'budynek'} – ${e.used}${e.reserved ? ` (+${e.reserved} w drodze)` : ''}/${e.capacity} miejsc. Zwierzęta częściej chorują, wkrótce zabraknie miejsca na młode.`, 'warn', 6000);
      break;
    }
    case 'holdingPen':
      game.attention?.('zwierzęta bez miejsca');
      T.show(`🚧 ${e.count} ${e.count === 1 ? 'zwierzę nie zmieściło się' : 'zwierząt nie zmieściło się'} w budynkach – czekają w tymczasowym kojcu u sąsiada (przycisk 🚧).`, 'warn', 6000);
      break;
    case 'holdingSold':
      T.show(`💰 Skup kupił ${e.count} ${e.count === 1 ? 'zwierzę' : 'zwierząt'} z kojca za ${zl(e.total)}.`, 'good', 3000);
      break;
    case 'holdingPlaced':
      T.show('🏠 Zwierzę wróciło z kojca do budynku.', 'good', 2500);
      break;
    case 'breedingSet':
      T.show(e.on ? '💕 Para połączona – młode będą się pojawiać, gdy jest miejsce.' : '🚧 Samiec oddzielony – żadnych nowych ciąż, dopóki nie połączysz pary.', 'info', 3500);
      break;
    // etap 5.1: automatyka, obchód, raport pomocnika
    case 'deviceBought': {
      const d = data.automation.devices[e.device];
      T.show(`${d?.icon ?? '⚙️'} ${d?.name ?? 'Urządzenie'} zamontowane – mniej codziennej roboty.`, 'good', 3000);
      break;
    }
    case 'helperReport': {
      if (!e.missed?.length) break;
      const H = data.balance.helper;
      const why = [...new Set(e.missed.map((m) => H.missedReasons[m.reason] ?? m.reason))].join(', ');
      T.show(`📋 ${e.name} wczoraj nie zdążył ze wszystkim (${e.missed.length}× – ${why}). Zajrzyj do okna pomocników.`, 'warn', 6000);
      break;
    }
    case 'helperRefused':
      T.show(`🙅 ${e.name} nie chce pracować przy ulach: ${ERRORS[e.reason] ?? 'tego nie zrobię'}`, 'info', 4000);
      break;
    default:
  }
}
