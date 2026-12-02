// Układ mapy (w metrach). Mapa ma 120×120 m, środek w (0, 0).
// Oś X: zachód → wschód, oś Z: północ → południe.
// W kolejnych etapach (budowanie) pozycje budynków gracza przejdą do stanu symulacji.
export const MAP = { size: 120, half: 60, cameraLimit: 54 };

// Polna droga przez wieś (punkty środka drogi).
export const ROAD_MAIN = [
  [-62, 10], [-46, 9], [-32, 5], [-18, 2], [-4, 2], [10, 1], [24, -3], [38, -7], [50, -6], [62, -2],
];
// Dróżka do gospodarstwa gracza.
export const ROAD_FARM = [[6, 1.6], [7, 6], [9, 11], [12, 14.5]];
export const ROAD_WIDTH = 3.4;

export const POND = { x: -30, z: 27, r: 7.5 };

export const FARM = {
  // ogrodzona działka gracza
  minX: 10, maxX: 34, minZ: 14, maxZ: 34,
  gate: { x: 13, z: 14, width: 3 },
  house: { x: 15, z: 20, rot: Math.PI },
};

export const COOPS = {
  coop1: {
    x: 26, z: 20, rot: 0,
    // wybieg kur (prostokąt) – kury chodzą tylko w nim
    run: { minX: 21.5, maxX: 31.5, minZ: 22.3, maxZ: 31.5 },
    feeder: { x: 24, z: 27.5 },
  },
};

export const SHOP = { x: 2, z: -7.5, rot: 0 };
export const CHURCH = { x: -20, z: -14, rot: 0 };
export const WELL = { x: -9, z: -4 };
export const SHRINE = { x: 8.5, z: -1.5 };

// Domy wsi: x, z, obrót (w radianach – front domu patrzy w stronę drogi)
export const HOUSES = [
  { x: -42, z: 1, rot: 0, w: 6, d: 4.6, style: 0 },
  { x: -33, z: -4, rot: 0, w: 5.4, d: 4.4, style: 1 },
  { x: -36, z: 16, rot: Math.PI, w: 5.8, d: 4.5, style: 2 },
  { x: -24, z: 10, rot: Math.PI, w: 5, d: 4.2, style: 3 },
  { x: -12, z: 10.5, rot: Math.PI, w: 6.4, d: 4.8, style: 4 },
  { x: -6, z: -7, rot: 0, w: 5.2, d: 4.4, style: 5 },
  { x: 14, z: -8, rot: 0, w: 5.6, d: 4.5, style: 6 },
  { x: 24, z: -12, rot: 0.15, w: 6, d: 4.6, style: 7 },
  { x: 36, z: -15, rot: 0.2, w: 5.2, d: 4.3, style: 1 },
  { x: 42, z: 3, rot: Math.PI - 0.1, w: 5.8, d: 4.5, style: 3 },
];

// Obszary, na których nie sadzimy drzew i krzaków: prostokąty [minX, minZ, maxX, maxZ]
export const KEEP_CLEAR_RECTS = [
  [FARM.minX - 1.5, FARM.minZ - 1.5, FARM.maxX + 1.5, FARM.maxZ + 1.5],
  [SHOP.x - 6, SHOP.z - 5, SHOP.x + 6, SHOP.z + 5],
  [CHURCH.x - 7, CHURCH.z - 10, CHURCH.x + 7, CHURCH.z + 10],
  [WELL.x - 3, WELL.z - 3, WELL.x + 3, WELL.z + 3],
];
