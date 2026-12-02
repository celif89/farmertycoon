# 🐔 Kokoszkowo – od dwóch kur do potęgi gospodarza

Przeglądarkowa gra typu **lekki tycoon / strategia ekonomiczna o polskiej wsi**, w przytulnym stylu low-poly („zabawkowa diorama”).
Zaczynasz od dwóch kur i małego kurnika, a docelowo zostaniesz najważniejszym gospodarzem w regionie.

**Zagraj:** https://celif89.github.io/farmertycoon/ (po włączeniu GitHub Pages – patrz niżej)

Aktualnie gotowy jest **etap 1 – „Podwórko”**: wieś z kościółkiem, sklepem i mieszkańcami, dzień i noc,
kury (chodzą, dziobią, wieczorem wracają do kurnika), zbiór jajek, karmienie, sprzedaż w sklepie, zakup kur i zapis gry.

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
| Pauza / prędkość ×1 ×2 ×4 | Spacja / 1 / 2 / 3 albo przyciski w górnym pasku |
| Okno kurnika lub sklepu | kliknij budynek |
| Zaczepienie kury | kliknij kurę 🙂 |
| Menu (zapis, wczytanie, eksport, import) | przycisk „☰ Menu” albo Esc |

Pętla gry: **kury znoszą jajka → zbierasz je z kurnika → sprzedajesz w sklepie „U Krysi” → kupujesz paszę i nowe kury**.
Głodna kura nie znosi jajek, a po 3 dniach bez paszy wyraźnie smutnieje. Niezebrane jajka psują się po 2 dniach.
Cel etapu 1: **zbierz 6 kur**.

Gra zapisuje się sama co dzień gry (i przy zamknięciu karty). W menu można też zapisać ręcznie oraz wyeksportować/zaimportować plik zapisu.

## Testy

```bash
npm test
```

Testy jednostkowe (Vitest): ekonomia, kury, jajka, zapis gry, powtarzalność losowania, zasady architektury.

```bash
npm run sim
```

Symulacja 30 dni gry **bez grafiki** (w Node) z prostą automatyczną strategią; wypisuje tabelkę dzień po dniu i podsumowanie.
Opcje: `npm run sim -- --days 60 --seed 7`.

## Publikacja (GitHub Pages)

Workflow `.github/workflows/deploy.yml` po każdym wypchnięciu zmian na gałąź `main` uruchamia testy, buduje grę (`vite build`) i publikuje katalog `dist/`.
Jednorazowo trzeba włączyć Pages w repozytorium: **Settings → Pages → Build and deployment → Source: GitHub Actions**.
Na pozostałych gałęziach działa workflow `Testy` (testy + symulacja + build, bez publikacji).

## Struktura projektu

```
src/
  sim/    czysta logika gry (bez Three.js i DOM) – działa też w Node
  view/   grafika Three.js: teren, budynki, kury, kamera, dzień/noc, efekty
  ui/     interfejs HTML/CSS: górny pasek, okna, samouczek, podpowiedzi
  data/   liczby i ustawienia gry w JSON (ceny, wydajność, czasy...)
  main.js łączy wszystko i prowadzi pętlę gry
scripts/simulate.js   symulacja bez grafiki (npm run sim)
tests/                testy Vitest
docs/GDD.md           założenia gry i plan etapów
CLAUDE.md             zasady projektu dla kolejnych sesji pracy
```

Balans gry zmienia się w plikach `src/data/*.json` – bez dotykania kodu.
