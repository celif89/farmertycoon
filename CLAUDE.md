# CLAUDE.md – zasady projektu „Kokoszkowo” (farmertycoon)

Gra przeglądarkowa: lekki tycoon o polskiej wsi. Three.js + Vite, JavaScript (moduły ES), UI w HTML/CSS.
Autor nie jest programistą: kod pisze Claude. Komentarze najważniejszych miejsc **po polsku**, teksty w grze po polsku.
Na końcu każdego etapu: podsumowanie po polsku + instrukcja „dla nie-programisty”.

## Architektura (obowiązkowa)

- `src/sim/` – czysta logika gry (stan, czas, zwierzęta, ekonomia, cele, zapis).
  - **Nie importuj Three.js ani niczego z DOM** (`document`, `window`, `localStorage`). Musi działać w Node.
  - **Żadnego `Math.random()`** – tylko generator z ziarnem `src/sim/rng.js` (stan w `state.rng`).
  - Stan gry to zwykły obiekt JSON (bez klas/funkcji) → zapis = `JSON.stringify`.
  - Publiczne API: `src/sim/index.js`.
- `src/view/` – Three.js. Tylko **czyta** stan symulacji i reaguje na jej zdarzenia. Ma własną losowość (`view/rand.js`), która nie wpływa na wynik gry.
- `src/ui/` – HUD i okna (HTML/CSS). Akcje gracza wysyła wyłącznie przez `game.dispatch(command)`.
- `src/main.js` – pętla gry, prędkości czasu, zapis w localStorage, spina sim/view/ui.

### Polecenia (commands)
Każda akcja gracza to obiekt, np. `{ type: 'collectEggs', coopId }`, `{ type: 'sell', item: 'egg', qty }`,
`{ type: 'buy', item: 'feed', qty }`, `{ type: 'buyHen' }`, `{ type: 'fillFeeder', coopId, bags? }`.
Jedyne wejście: `Simulation.dispatch(command)` → `{ ok, events }` albo `{ ok: false, error: 'kod' }`.
Kody błędów tłumaczy `src/ui/texts.js`. Ta sama ścieżka posłuży botom (etap 2) i sieci (etap 6).
Nowe polecenie = nowy handler w `src/sim/commands.js` + test.

### Zdarzenia
Symulacja emituje zdarzenia (`eggLaid`, `henAte`, `eggsCollected`, `sold`, `bought`, `henBought`, `feederFilled`,
`eggsSpoiled`, `henSad`, `dayStarted`, `goalCompleted`). Widok i UI subskrybują je przez `sim.on(type | '*', fn)`.

### Czas
Stały krok symulacji = **1 minuta gry** (`Simulation.step()`), niezależnie od FPS.
1 dzień gry = 240 s realnie przy ×1 (`balance.json → time`). Widok interpoluje (minuta + ułamek `acc`).

### Dane
Wszystkie liczby balansu w `src/data/*.json` (`balance`, `items`, `animals`, `buildings`, `villages`). Nie wpisuj liczb gry w kod.
Każda cena przechodzi przez `getPrice(state, data, villageId, item)` w `src/sim/economy.js` – w etapie 2 zostanie podmieniona na rynek dynamiczny.

### Modele 3D
Tworzone wyłącznie przez `createModel(name, opts)` z `src/view/models/registry.js`.
Na razie proceduralne (low-poly, `flatShading`, paleta `src/view/palette.js`). Podmiana na `.glb` = `registerModel(name, fabryka)` w jednym miejscu.
Statyczne bryły scalaj (`view/merge.js`), dużo powtarzalnych obiektów → `InstancedMesh`.

### Zapis gry
`{ version, savedAt, state, ui }`. Zmiana struktury stanu → podbij `SAVE_VERSION` w `src/sim/state.js` i dopisz migrację w `src/sim/save.js`.

## Konwencje
- Moduły ES, 2 spacje, średniki, pojedyncze cudzysłowy.
- Nazwy w kodzie po angielsku, komentarze i teksty po polsku.
- Kwoty zaokrąglaj `roundMoney()`.
- Przed commitem: `npm test`, `npm run sim`, `npm run build`.
- Paleta ciepła i miękka, bez czystej czerni. Gra ma wyglądać jak zabawkowa diorama i „żyć”.

## Plan etapów
1. **Podwórko** ✅ – kamera, teren, wieś, kurnik, kury z animacją, dzień/noc, zbiór jajek, karmienie, sklep, zapis.
2. Targ i konkurencja – dynamiczne ceny, rozbudowa stada, pory roku, zdarzenia losowe, 2 konkurentów AI, poziomy trudności, przyspieszona symulacja do testów balansu.
3. Obora i pole – krowy, świnie, uprawy, własna pasza; docelowa oprawa graficzna (.glb).
4. Region – sąsiednie wsie z rynkami, transport, kontrakty, reputacja, bank i kredyt.
5. Potęga – pracownicy, maszyny, przetwórstwo, ranking gospodarzy, warunki zwycięstwa.
6. Multiplayer i wydanie.

Nie implementuj rzeczy z przyszłych etapów „przy okazji” – ale projektuj tak, by łatwo je dodać.

## Komendy
- `npm run dev` – gra lokalnie, `npm run build` – wersja produkcyjna (`base: /farmertycoon/`).
- `npm test` – Vitest, `npm run sim [-- --days N --seed S]` – symulacja bez grafiki.
- Publikacja: push na `main` → `.github/workflows/deploy.yml` → GitHub Pages.
