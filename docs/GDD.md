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

## Etap 2 – targ i konkurencja (skrót)
- **Sklep „U Krysi”**: bezpieczny, ale tani skup z dziennym limitem (kto pierwszy, ten lepszy); pasza „na zeszyt”.
- **Targ** przy kościele (środa i sobota 6–13): żywa cena (podaż, pora roku, święta), własna cena na straganie, wykres 14 dni.
- **Pory roku** (w etapie 2 rok = 4 × 7 dni, od etapu 3 – 4 × 10): wygląd wsi, długość dnia, nieśność, pasza, ceny; Wielkanoc i Święta.
- **Stado**: kogut (zapłodnienie), owoskop, kwoka i inkubator, pisklęta, starzenie i rosół, rozbudowa kurnika (6/12/24), drugi kurnik.
- **Sąsiedzi**: Tani Heniek (dużo kur, zbija cenę, zaniedbuje) i pani Grażyna (mniej kur, jakość, drożej) – te same zasady co gracz.
- **Zdarzenia**: lis, choroba (weterynarz/szczepienie), kura na dachu kościoła, hurtownik, festyn z konkursem, mróz (ocieplenie).
- **Reputacja 0–100**, **PD i poziomy** z odblokowaniami, **drzewko umiejętności** (Hodowca, Kupiec, Gospodarz).
- **Poziomy trudności**: Spokojna wieś, Normalny, Twardy gospodarz + własne ustawienia.

## Etap 3 – grywalność, hodowla i większa mapa (skrót)
- **Codzienna opieka**: woda i czystość kurnika (wpływ na nieśność, choroby i reputację), pomocnik ze wsi z listą zadań.
- **Tablica zamówień** mieszkańców (jajka, rasowe jajka, pisklęta, kogut, kura na rosół) – terminy, pilne zamówienia, reputacja.
- **Rasy kur**: zwykłe, rasowe (zielononóżka, żółtonóżka – jajka premium), rzadka czubatka, legendarna Złotopióra (złote jajka).
  Dziedziczenie po rodzicach z małą szansą awansu, **Księga kur**, kolekcjoner w busiku, umiejętności hodowcy.
- **Większa mapa**: działki na sprzedaż i licytacje, stawianie kurników na siatce z podglądem, obrotem i kolizjami.
- **Wygoda**: prędkość ×8, „Przewiń do…” (rano, targ, wylęg) z zatrzymaniem na ważnych zdarzeniach, małe dymki z historią,
  zakładki i przesuwane okna, skala interfejsu, statystyki z wykresami i karta kury, drobne zdarzenia dnia.

## Czas
1 dzień gry ≈ 4 minuty przy prędkości ×1; prędkości: pauza, ×1, ×2, ×4, ×8. Dzień i noc wpływają na zachowanie kur i mieszkańców.
Rok gry = 4 pory × 10 dni (40 dni); zimą dzień krótszy, latem dłuższy.

## Plan etapów
1. **Podwórko (MVP cz. 1)** – kamera, teren, wieś, kurnik, 2 kury z animacją, dzień/noc, zbiór jajek, karmienie, sklep, zapis gry.
2. **Targ i konkurencja** – targ z dynamiczną ceną, rozbudowa stada, pory roku, zdarzenia losowe, 2 konkurentów AI, poziomy trudności, przyspieszona symulacja do testów balansu.
3. **Grywalność, hodowla i większa mapa** – opieka, pomocnik, zamówienia, rasy, działki i licytacje, wygodniejszy interfejs, statystyki.
4. **Obora i pole** – krowy, świnie, uprawy, własna pasza; docelowa oprawa graficzna.
5. **Region** – sąsiednie wsie z własnymi rynkami, transport, kontrakty, reputacja, bank i kredyt.
6. **Potęga** – pracownicy, maszyny, przetwórstwo, ranking gospodarzy, warunki zwycięstwa.
7. **Multiplayer i wydanie.**

## Technologia (skrót)
Three.js + Vite, logika gry (`src/sim`) oddzielona od grafiki (`src/view`) i interfejsu (`src/ui`).
Akcje jako polecenia (`dispatch`), stały krok czasu, dane w JSON, losowość z ziarnem, zapis do JSON
(localStorage + eksport/import pliku), symulacja bez grafiki (`npm run sim`) i testy (Vitest).
Publikacja: GitHub Pages przez GitHub Actions.
