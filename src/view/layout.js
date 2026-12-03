// Układ wsi (w metrach). Mapa 120×120 m, środek w (0, 0). X: zachód → wschód, Z: północ → południe.
// Działki gospodarstw, sklep i targ są w src/data/map.json (symulacja też ich używa).
// Tu zostaje tylko „dekoracja” wsi: droga, staw, domy sąsiadów, kościół.
import map from '../data/map.json' with { type: 'json' };
import { roadPath, roadChains } from '../sim/nav/roads.js';

export const MAP = { size: map.size ?? 200, half: (map.size ?? 200) / 2, cameraLimit: (map.size ?? 200) / 2 - 8 };
export const PLOTS = map.plots;
export const PLACES = map.places;

// Drogi: graf w map.json (roads) – ten sam, po którym jeżdżą pojazdy i chodzą krowy (src/sim/nav).
const navData = { map };
const mainIds = roadPath(navData, map.roads.west, map.roads.town);
export const ROAD_MAIN = mainIds.map((id) => map.roads.nodes[id]);
// Dróżki do gospodarstw (od głównej drogi do bramy): gracz, Heniek, Grażyna
export const ROAD_BRANCHES = ['plot1', 'plot2', 'plot3'].map((plotId) => {
  const ids = roadPath(navData, map.plots[plotId].gate.road, map.roads.town);
  const k = ids.findIndex((id) => mainIds.includes(id));
  return ids.slice(0, k + 1).reverse().map((id) => map.roads.nodes[id]);
});
/** Wszystkie drogi do rysowania: główna w całości + pozostałe łańcuchy (dróżki i drogi polne). */
export const ROAD_DRAW = [
  { kind: 'main', pts: ROAD_MAIN.map(([x, z]) => ({ x, z })) },
  ...roadChains(navData).filter((c) => c.kind !== 'main'),
];
export const ROAD_WIDTH = 3.4;

export const POND = { x: -30, z: 27, r: 7.5 };

export const SHOP = PLACES.shop;
export const MARKET = PLACES.market;
export const CHURCH = { x: -20, z: -14, rot: 0 };
export const WELL = { x: -9, z: -4 };
export const SHRINE = { x: 8.5, z: -1.5 };

// Domy sąsiadów: x, z, obrót (front domu w stronę drogi)
export const HOUSES = [
  { x: -42, z: 1, rot: 0, w: 6, d: 4.6, style: 0 },
  { x: -32, z: -4.5, rot: 0, w: 5.4, d: 4.4, style: 1 },
  { x: -36, z: 16, rot: Math.PI, w: 5.8, d: 4.5, style: 2 },
  { x: -24, z: 10, rot: Math.PI, w: 5, d: 4.2, style: 3 },
  { x: -12, z: 10.5, rot: Math.PI, w: 6.4, d: 4.8, style: 4 },
  { x: 14, z: -8, rot: 0, w: 5.6, d: 4.5, style: 6 },
  { x: 24, z: -12, rot: 0.15, w: 6, d: 4.6, style: 7 },
  { x: 36, z: -15, rot: 0.2, w: 5.2, d: 4.3, style: 1 },
  { x: 42, z: 3, rot: Math.PI - 0.1, w: 5.8, d: 4.5, style: 3 },
  { x: 16, z: -26, rot: 0, w: 5.2, d: 4.4, style: 5 },
];

const plotRects = Object.values(PLOTS).map((p) => [p.rect[0] - 1.5, p.rect[1] - 1.5, p.rect[2] + 1.5, p.rect[3] + 1.5]);
export const HOME_PLOT_IDS = Object.entries(PLOTS).filter(([, p]) => p.home).map(([id]) => id);

// Obszary bez drzew i krzaków: [minX, minZ, maxX, maxZ]
export const KEEP_CLEAR_RECTS = [
  ...plotRects,
  [SHOP.x - 6, SHOP.z - 5, SHOP.x + 6, SHOP.z + 5],
  [CHURCH.x - 7, CHURCH.z - 10, CHURCH.x + 7, CHURCH.z + 10],
  [WELL.x - 3, WELL.z - 3, WELL.x + 3, WELL.z + 3],
  [MARKET.rect[0] - 1, MARKET.rect[1] - 1, MARKET.rect[2] + 1, MARKET.rect[3] + 1],
];
