# 🐔 Kokoszkowo – od dwóch kur do potęgi gospodarza

Przeglądarkowa gra typu **lekki tycoon / strategia ekonomiczna o polskiej wsi**, w przytulnym stylu low-poly („zabawkowa diorama”).
Zaczynasz od dwóch kur i małego kurnika, a docelowo zostaniesz najważniejszym gospodarzem w regionie.

**Zagraj:** https://celif89.github.io/farmertycoon/ (po włączeniu GitHub Pages – patrz niżej)

Gotowe są **etap 1 – „Podwórko”**, **etap 2 – „Targ i konkurencja”** i **etap 3 – „Grywalność, hodowla i większa mapa”**:
wieś z kościółkiem, sklepem „U Krysi”, targiem przy kościele i trzema gospodarstwami (twoim, Taniego Heńka i pani Grażyny),
pory roku (śnieg zimą, złota jesień), kury z wiekiem, kogut, owoskop, kwoki i pisklęta, inkubator, rozbudowa kurnika i drugi kurnik,
żywa cena na targu z wykresem, zdarzenia losowe (lis, choroba, kura na dachu kościoła, hurtownik, festyn, mróz), reputacja,
poziomy gospodarza z drzewkiem umiejętności, trzy poziomy trudności i zapis gry.
W etapie 3 doszły: woda i sprzątanie kurnika, pomocnik ze wsi, tablica zamówień mieszkańców, rasy kur (od zwykłych po legendarną Złotopiórą)
z Księgą kur i kolekcjonerem, działki z licytacjami, stawianie kurników na siatce, statystyki z wykresami i kartą każdej kury,
prędkość ×8, „Przewiń do…” oraz mniejsze, przesuwane okna z dymkami i historią powiadomień pod 🔔.

## Jak uruchomić na własnym komputerze

Potrzebny jest [Node.js](https://nodejs.org/) w wersji 20.19 lub nowszej (najlepiej 22 LTS).

```bash
npm install
```

```bash
npm run dev
```

Potem otwórz w przeglądarce adres, który pojawi się w terminalu (zwykle http://localhost:5173/).

## Jak grać

| Akcja | Sterowanie |
| --- | --- |
| Przesuwanie widoku | przeciągnij lewym przyciskiem myszy albo WASD / strzałki |
| Przybliżanie / oddalanie | kółko myszy (aż do zbliżenia na kurę) |
| Obrót kamery o 90° | Q / E |
| Pauza / prędkość ×1 ×2 ×4 ×8 | Spacja / 1 / 2 / 3 / 4 albo przyciski w górnym pasku |
| Przewiń do rana / targu / wylęgu | przycisk ⏭ w górnym pasku (zatrzymuje się na ważnych zdarzeniach) |
| Okno kurnika lub sklepu | kliknij budynek |
| Karta kury (biografia, rodzice, nagrody) | kliknij swoją kurę |
| Statystyki z wykresami / zamówienia | I / O |
| Stawianie kurnika | B → „Postaw nowy kurnik”, R obraca, klik stawia, Esc anuluje |
| Przesuwanie okna | przeciągnij za nagłówek; skala interfejsu w Menu |
| Drzewko umiejętności / budowa | K / B (albo przyciski w lewym panelu) |
| Menu (zapis, wczytanie, eksport, import, trudność) | przycisk „☰ Menu” albo Esc |
| Panel testowy (przeskok czasu, zdarzenia) | F9 – tylko w `npm run dev` albo z `?debug=1` na końcu adresu |

Pętla gry: **kury znoszą jajka → zbierasz je → sprzedajesz u Krysi (tanio, z limitem) albo na targu (środa i sobota, żywa cena)
→ kupujesz paszę, kury, koguta, rozbudowujesz kurnik → wyprzedzasz sąsiadów w rankingu na tablicy ogłoszeń**.
Cele w panelu „📌 Na dziś” po kolei: 6 kur → 50 jajek na targu → 5 zamówień → pierwsze pisklęta → pierwsza kura rasowa → kurnik poziomu 2 → wyprzedź Heńka.

Gra zapisuje się sama co dzień gry (i przy zamknięciu karty). W menu można też zapisać ręcznie oraz wyeksportować/zaimportować plik zapisu.

## Testy

```bash
npm test
```

Testy jednostkowe (Vitest): ekonomia, kury, jajka, zapis gry, powtarzalność losowania, zasady architektury.

```bash
npm run sim
```

Symulacja **bez grafiki** (w Node): gracz-bot i oba boty grają 3 lata gry; wypisuje tabelkę tydzień po tygodniu i raport.

```bash
npm run sim -- --runs 50
```

Raport balansu z 50 przebiegów dla każdej z 4 strategii gracza (ostrożna, agresywna cenowo, hodowca, zamówieniowiec): mediana i rozrzut gotówki,
kur, majątku i miejsca w rankingu po 1 i 3 latach, bankructwa, średnie ceny w porach roku, dni awansów, akcje na dzień, zamówienia, rasy i Złotopiórą oraz **ostrzeżenia balansu**.
Inne opcje: `--days 160`, `--seed 7`, `--difficulty hard`, `--strategy careful`. Wyniki i uzasadnienie liczb: [docs/BALANS.md](docs/BALANS.md).

## Publikacja (GitHub Pages)

Workflow `.github/workflows/deploy.yml` po każdym wypchnięciu zmian na gałąź `main` uruchamia testy, buduje grę (`vite build`) i publikuje katalog `dist/`.
(Pages jest już włączone: Settings → Pages → Source: GitHub Actions.)
Na pozostałych gałęziach działa workflow `Testy` (testy + symulacja + build, bez publikacji).

## Struktura projektu

```
src/
  sim/    czysta logika gry (bez Three.js i DOM) – działa też w Node
          ai/ – boty, events/ – zdarzenia losowe, market.js – sklep i targ
  view/   grafika Three.js: teren, budynki, kury, kamera, dzień/noc, efekty
  ui/     interfejs HTML/CSS: górny pasek, okna, samouczek, podpowiedzi
  data/   liczby i ustawienia gry w JSON (ceny, wydajność, czasy...)
  main.js łączy wszystko i prowadzi pętlę gry
scripts/simulate.js   symulacja bez grafiki (npm run sim)
tests/                testy Vitest
docs/GDD.md           założenia gry i plan etapów
docs/BALANS.md        wybrane liczby balansu i wyniki symulacji
CLAUDE.md             zasady projektu dla kolejnych sesji pracy
```

Balans gry zmienia się w plikach `src/data/*.json` – bez dotykania kodu.
