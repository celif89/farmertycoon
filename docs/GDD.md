# Kokoszkowo – założenia gry (GDD, wersja skrócona)

## Wizja
Przeglądarkowa gra typu **lekki tycoon / strategia ekonomiczna o polskiej wsi**. Gracz zaczyna od **dwóch kur**
i rozwija gospodarstwo, aż stanie się najważniejszym gospodarzem w regionie, z którym handlują sąsiednie wsie.
Ton: ciepło, z humorem. Styl: „cozy” low-poly (inspiracje: Townscaper, Islanders, Dorfromantik) – wieś jak
zabawkowa diorama, która **żyje**: drzewa kołyszą się na wietrze, mieszkańcy spacerują, kury dziobią, w oknach wieczorem pali się światło.

## Filary
1. **Przytulność i życie** – ładna, animowana grafika nawet na prostych bryłach.
2. **Czytelna ekonomia** – proste decyzje (zbierz, nakarm, sprzedaj, zainwestuj), które z czasem nabierają głębi.
3. **Polska wieś z przymrużeniem oka** – imiona kur (Halinka, Zenobia…), sklep „U Krysi”, kapliczka, sołtys.

## Pętla rozgrywki (etap 1)
Kury znoszą jajka (nakarmiona kura ~0,8 jajka dziennie) → gracz zbiera jajka z kurnika → sprzedaje w sklepie
→ kupuje paszę (karmnik) i nowe kury → więcej jajek. Głodna kura nie znosi, po 3 dniach smutnieje.
Niezebrane jajka psują się po 2 dniach. Mini-cel: 6 kur.

## Czas
1 dzień gry ≈ 4 minuty przy prędkości ×1; prędkości: pauza, ×1, ×2, ×4. Dzień i noc wpływają na zachowanie kur i mieszkańców.

## Plan etapów
1. **Podwórko (MVP cz. 1)** – kamera, teren, wieś, kurnik, 2 kury z animacją, dzień/noc, zbiór jajek, karmienie, sklep, zapis gry.
2. **Targ i konkurencja** – targ z dynamiczną ceną, rozbudowa stada, pory roku, zdarzenia losowe, 2 konkurentów AI, poziomy trudności, przyspieszona symulacja do testów balansu.
3. **Obora i pole** – krowy, świnie, uprawy, własna pasza; docelowa oprawa graficzna.
4. **Region** – sąsiednie wsie z własnymi rynkami, transport, kontrakty, reputacja, bank i kredyt.
5. **Potęga** – pracownicy, maszyny, przetwórstwo, ranking gospodarzy, warunki zwycięstwa.
6. **Multiplayer i wydanie.**

## Technologia (skrót)
Three.js + Vite, logika gry (`src/sim`) oddzielona od grafiki (`src/view`) i interfejsu (`src/ui`).
Akcje jako polecenia (`dispatch`), stały krok czasu, dane w JSON, losowość z ziarnem, zapis do JSON
(localStorage + eksport/import pliku), symulacja bez grafiki (`npm run sim`) i testy (Vitest).
Publikacja: GitHub Pages przez GitHub Actions.
