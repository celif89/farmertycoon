# Balans – etap 2 (wartości i uzasadnienie)

Wszystkie liczby są w `src/data/*.json`. Raport: `npm run sim -- --runs 50` (3 strategie gracza-bota × 50 przebiegów × 3 lata gry, trudność Normalna).
Rok gry = 4 pory × 7 dni = **28 dni**, więc „3 lata” = 84 dni.

## Najważniejsze liczby

| Co | Wartość | Dlaczego |
| --- | --- | --- |
| Jajko u Krysi | 1,20 zł (Krysia sprzedaje po 1,90 zł) | „bezpiecznie, ale tanio” – wyraźnie mniej niż targ |
| Limit skupu Krysi | 20 jajek dziennie dla całej wsi, na gospodarstwo 6 + 0,08 × reputacja (≈10) | kto pierwszy, ten lepszy; Grażyna sprzedaje o 6:05 |
| Targ (śr./sob. 6–13) | cena bazowa 1,80 zł, popyt 60 jajek na targ | targ ma być wyraźnie opłacalniejszy, ale ograniczony |
| Zbijanie ceny | −2% za każde jajko ponad popyt, minimum 40%, powrót 15% różnicy dziennie | czytelny, stroimy w JSON |
| Pory roku – nieśność | wiosna 110%, lato 100%, jesień 80%, zima 55% | zgodnie z założeniami |
| Pory roku – cena jajek | wiosna ×1,0, lato ×0,95, jesień ×1,05, zima ×1,2; Wielkanoc ×1,6, Święta ×1,5 | zimą mniej jajek → drożej |
| Pasza | 8 zł za worek 40 porcji (≈0,2 zł/kurę/dzień), zimą ×1,3 | kura zarabia ok. 0,7–1 zł/dzień netto |
| Kura / kogut | 15 zł / 25 zł; rosół 6 zł, kogut skup 9 zł | kura zwraca się w ok. 2–3 tygodnie gry |
| Kurnik | poz. 1: 6 miejsc; poz. 2: 12 (120 zł); poz. 3: 24 (300 zł); drugi kurnik 150 zł | rozbudowa możliwa ok. 2. tygodnia gry |
| Wylęg | kogut → 70% zapłodnionych; kwoka 80%, inkubator 70%; 3 dni wylęgu, 7 dni dorastania; 45% piskląt to koguty | prześwietlenie (owoskop) eliminuje „ślepe” jajka |
| Starzenie | spadek nieśności od 56 dni (2 lata), koniec przy 140 dniach | starą kurę opłaca się sprzedać na rosół |
| PD | próg = 45 × poziom^1,4; jajko zebrane 4 PD, sprzedane 3–4 PD, pierwszy raz 60, cel 150 | poziom 2 w 1. dniu, 5 ok. 7. dnia, 7 ok. 30. dnia |

## Gospodarstwa komputerowe

- **Tani Heniek**: start 3 kury i 30 zł. Wydaje wszystko na kury i rozbudowę, sprzedaje na targu po 85% ceny i idzie w dół za graczem.
  Paszę dosypuje dopiero do pustego karmnika i w połowie dni „zapomina” kupić worków, więc jego kury rano bywają głodne (mniej jajek, 2,5× większa szansa choroby).
- **Pani Grażyna**: start 3 kury i 70 zł. Trzyma mniej kur (70% miejsc), szczepi, ma koguta i owoskop. Sprzedaje drożej (112% ceny), rano wykupuje limit u Krysi.
  Gdy cena na targu jest zbita poniżej 85%, zabiera jajka ze straganu i czeka.

## Wyniki raportu (Normalny)

| Strategia gracza-bota | Po 1 roku: majątek gracz / Heniek / Grażyna | Po 3 latach | Gracz 1. po 3 latach |
| --- | --- | --- | --- |
| ostrożna (cena rynkowa) | 260 / 253 / 228 zł | 584 / 517 / 277 zł | **70%** przebiegów |
| agresywna cenowo (−20%) | 244 / 254 / 231 zł | 412 / 511 / 274 zł | 17% |
| hodowca (wylęg zamiast kupowania) | 237 / 257 / 223 zł | 374 / 551 / 260 zł | 3% |

- Bankructwa: praktycznie zero na Normalnym (pojedyncze bankructwo Heńka na 90 przebiegów).
- Ceny na targu: wiosna ok. 2,15 zł, lato 1,55 zł, jesień 1,70 zł, zima 2,45 zł. Cena prawie nigdy nie spada do minimum.
- Poziomy gracza (ostrożny): poz. 2 – dzień 1, poz. 5 – dzień 7, poz. 7 – dzień ok. 32.
- Cel „6 kur” – ok. 6. dnia, „50 jajek na targu” – ok. 20. dnia.

**Wniosek:** rozsądny gracz (sprzedaje po cenie rynkowej, rozbudowuje się) po roku idzie łeb w łeb z Heńkiem, a po 2–3 latach go wyprzedza.
Zbijanie ceny się nie opłaca (zgodnie z założeniem), a sam wylęg bez dokupowania kur jest wolniejszy niż kupowanie kur.
Ostrzeżenia raportu dla strategii „agresywna” i „hodowca” są więc **zamierzone**: pokazują, że te strategie same w sobie przegrywają z Heńkiem.

## Co warto obserwować w etapie 3

- Hodowla jest mało opłacalna (kogut zajmuje miejsce, kwoka nie niesie się 3 dni, prawie połowa piskląt to koguty).
  Jeśli ma być ważną ścieżką, warto podnieść cenę koguta w skupie albo dodać rasy o lepszej nieśności tylko z wylęgu.
- Po 3 latach wieś ma razem ok. 40 kur. Przy większej skali trzeba będzie podnieść popyt na targu (rozwój wsi, sąsiednie wsie w etapie 4).
