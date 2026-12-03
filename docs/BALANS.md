# Balans – etap 3 (wartości i uzasadnienie)

Wszystkie liczby są w `src/data/*.json`. Raport: `npm run sim -- --runs 50 --days 160`
(4 strategie gracza-bota × 50 przebiegów × 4 lata gry, trudność Normalna; wyniki po 1 i po 3 latach).
Rok gry = 4 pory × **10 dni** = **40 dni** (w etapie 2 było 7 dni na porę). „3 lata” = 120 dni.

## Najważniejsze liczby

| Co | Wartość | Dlaczego |
| --- | --- | --- |
| Jajko u Krysi | 1,20 zł; rasowe 2,80 zł (limit 14/dzień); złote 18 zł | sklep zawsze tańszy niż targ i kolekcjoner |
| Limit skupu Krysi | 20 jajek dziennie dla wsi, na gospodarstwo 6 + 0,08 × reputacja | kto pierwszy, ten lepszy |
| Targ (śr./sob. 6–13) | cena bazowa 1,80 zł, popyt 60 jajek, −2% za jajko ponad popyt | bez zmian z etapu 2 |
| Pasza | 8 zł / worek 40 porcji, zimą ×1,3 | bez zmian |
| **Woda** | zużycie dziennie 0,1 + 0,6 × zajętość kurnika; bez wody nieśność ×0,5 | pełny kurnik trzeba poić codziennie |
| **Czystość** | brud dziennie 0,12 + 0,38 × zajętość; od 70% brudu choroba ×2,2; czysto → nieśność ×1,06 i +0,05 reputacji/dzień; słoma 1 zł | sprzątanie co 2–3 dni się opłaca |
| **Pomocnik** (od poz. 6) | 3 zł + 3 zł × umiejętność dziennie; obchody 8, 13, 18; nieobecny 12% (w festyn 50%); pomija zadanie 25% × (1 − umiejętność) | wygodny, ale nie za darmo – przy kilku kurach się nie opłaca |
| **Zamówienia** | ok. 3 aktywne naraz, gracz może wziąć 2; pilne ×1,3 ceny; niewykonane −2 reputacji | stały, przewidywalny dochód obok targu |
| **Rasy** | zwykłe (15 zł), rasowe: zielononóżka 45, żółtonóżka 42 (jajka „premium”); rzadka czubatka 140; legendarna Złotopióra 450 (złote jajka, nieśność 0,5) | rzadsze = droższe, ale mniej nośne |
| **Dziedziczenie** | rasa po matce albo ojcu (50/50); awans rzadkości 10% / 8% / 7%; czysta linia ×2; Złotopióra z dowolnego wylęgu 0,3% | Złotopióra ma być wydarzeniem, nie normą |
| **Kolekcjoner** | skup: kura rasowa 45, rzadka 140, legendarna 600 zł (koguty 55/160/700); jajko premium 3,5 zł, złote 28 zł. Sprzedaje kogut zielononóżka 95, żółtonóżka 90, kury 70/65, czubatka 240 (25%) | szybki start hodowli za gotówkę albo duża wypłata za rzadkie sztuki |
| **Działki** | cena = m² × 0,22 zł × teren (łąka 1, skraj lasu 0,85, nieużytek 0,7) × 1,4 przy drodze; licytacja co 12–18 dni, zapowiedź 3 dni, minimum 60% ceny | większa mapa, ale ziemia nie jest tania |
| Małe zdarzenia dnia | kot-złodziej, wizyta dzieci, jajko z dwoma żółtkami, zapowiedź festynu (szansa 5–6% dziennie) | wieś żyje, ale nie przeszkadzają w grze |
| PD | próg = 45 × poziom^1,4 | patrz tabela poziomów niżej |

## Gospodarstwa komputerowe

- **Tani Heniek**: start 3 kury i 30 zł. Kupuje dużo kur, zbija cenę, zaniedbuje paszę, a wodę i sprzątanie robi tylko w 85% dni. Przyjmuje mniej zamówień niż Grażyna (`orders: 0.4`) i też zatrudnia pomocnika.
  Bankrutuje w 1–7 przebiegach na 50 (zależnie od tego, jak gra gracz) – to zamierzone: pokazuje, że oszczędzanie na opiece się mści.
- **Pani Grażyna**: start 2 kury i 50 zł. Trzyma ok. 70% miejsc, szczepi, sprząta, ma koguta i owoskop, zatrudnia pomocnika.
  Od etapu 3 hoduje rasy (kupuje u kolekcjonera po rozbudowie kurnika, łączy kury z kogutem tej samej rasy) i przyjmuje połowę zamówień, które jej pasują (`orders: 0.5`).
- Boty korzystają z tych samych poleceń co gracz: woda, sprzątanie, zamówienia, licytacje działek, kolekcjoner, stawianie kurnika na siatce.
  Bot nie oddaje w zamówieniu jedynego koguta ani kur rasowych.

## Wyniki raportu (Normalny, 50 przebiegów na strategię)

| Strategia gracza-bota | Po 1 roku: majątek gracz / Heniek / Grażyna | Po 3 latach | 1. miejsce po 3 latach (gracz / Heniek / Grażyna) |
| --- | --- | --- | --- |
| ostrożna (cena rynkowa) | 282 / 303 / 269 zł | 958 / 811 / 939 zł | 28% / 22% / 50% |
| agresywna cenowo | 241 / 298 / 272 zł | 601 / 807 / 995 zł | 10% / 28% / 62% |
| **hodowca** (kogut, owoskop, wylęg ras) | 253 / 290 / 282 zł | 1161 / 880 / 1182 zł | **44%** / 12% / 44% |
| zamówieniowiec (jajka na zamówienia) | 308 / 269 / 280 zł | 1075 / 649 / 1394 zł | 38% / 6% / 56% |

- **Hodowca wygrywa w 44% przebiegów** (cel z założeń etapu 3: 35–50%) – hodowla jest teraz pełnoprawną ścieżką, a nie pułapką jak w etapie 2.
- Hodowca: pierwsza kura rasowa – mediana 52. dzień (50/50 przebiegów), ok. 6,8 rasowych/rzadkich kur na rok, **Złotopióra w 12 na 50 przebiegów** (mediana 119. dzień).
- Zamówienia: gracz „zamówieniowiec” realizuje sporą część zamówień wsi i wyprzedza Heńka, ale bez rozbudowy hodowli przegrywa z Grażyną.
- Akcje gracza-bota na dzień w 1. roku: mediana ok. 5 (4,2–5,7) – gra nie wymaga ciągłego klikania.
- Bankructwa: gracz 0, Grażyna 0, Heniek 1–7 na 50.
- Ceny na targu: wiosna ok. 1,9 zł, lato 1,55 zł, jesień 1,7 zł, zima 2,1 zł; cena nigdy nie spada do minimum.

### Tempo poziomów (mediana dnia)

| Strategia | poz. 5 | poz. 7 | poz. 10 |
| --- | --- | --- | --- |
| ostrożna | 10 | 37 | 87 |
| agresywna | 11 | 45 | 99 |
| hodowca | 16 | 54 | 104 |
| zamówieniowiec | 10 | 38 | 84 |

Cel: poziom 5 pod koniec 1. pory roku (dzień 10), poziom 7 pod koniec 1. roku (dzień 40).
Raport ostrzega, że **hodowca** awansuje wolniej (poz. 5 w 16. dniu, poz. 7 w 54. dniu) – to zamierzone:
hodowca na początku inwestuje w koguta i owoskop i mniej sprzedaje, a PD dostaje się głównie za sprzedaż. Nadrabia to później majątkiem.

## Co się zmieniło w liczbach w etapie 3 i dlaczego

- Pora roku 7 → 10 dni: więcej czasu na zaplanowanie wylęgu i zamówień; wszystkie „dni” w danych są liczone w nowym roku.
- Pomocnik tańszy (3 + 3 × umiejętność): wcześniej zjadał prawie cały zysk małego gospodarstwa.
- Szanse awansu rzadkości podniesione (10% / 8% / 7%), Złotopióra 0,3% z dowolnego wylęgu – wcześniej legendarna rasa praktycznie się nie zdarzała.
- Grażyna przyjmuje mniej zamówień (0,8 → 0,5): z kompletem zamówień, jajkami premium i kolekcjonerem wygrywała ok. 60% przebiegów niezależnie od tego, jak grał gracz.

## Co warto obserwować dalej

- Grażyna nadal jest najsilniejsza przy grze „agresywnej” – to dobrze (zbijanie ceny ma się nie opłacać), ale gdy w etapie 4 dojdą obora i pole, warto sprawdzić, czy jej przewaga nie rośnie.
- Jajka premium mają osobny limit u Krysi; gdy dojdą sąsiednie wsie z rynkami (etap 5), trzeba będzie dać im własny popyt na targu.
- Heniek bankrutuje kilka razy na 50 przebiegów – przy kredytach z etapu 5 może zamiast tego brać pożyczkę.
