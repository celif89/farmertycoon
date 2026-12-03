# Balans – etapy 3 i 4 (wartości i uzasadnienie)

## Etap 4: pole i obora

Raport: `npm run sim -- --runs 12 --strategy all` (7 strategii gracza-bota × 12 przebiegów, trudność Normalna, 120 dni = 3 lata).
Nowe strategie: **rolnik** (kury + pole), **oborowy** (krowy, łąka, mleko) i **mieszany** (pole, krowy i świnie w jednym cyklu paszowym).

| Strategia | Majątek gracza po 3 latach (mediana) | 1. miejsce gracz / Heniek / Grażyna | Akcje na dzień w 2. roku |
| --- | --- | --- | --- |
| ostrożna | 972 zł | 42% / 8% / 50% | 6,75 |
| agresywna | 564 zł | 0% / 42% / 58% | 5,32 |
| hodowca | 1091 zł | 50% / 8% / 42% | 5,25 |
| zamówieniowiec | 1114 zł | 58% / 0% / 42% | 6,96 |
| **rolnik** | 935 zł | 42% / 17% / 42% | 6,35 |
| **oborowy** | 1013 zł | 50% / 0% / 50% | 5,86 |
| **mieszany** | **1115 zł** | 50% / 8% / 42% | 5,94 |

- Cel „żadna ze strategii rolnik/oborowy/mieszany nie wygrywa > 55% ani < 15%, a mieszana jest lekko najlepsza” – **spełniony**
  (42–50% wygranych, mieszana ma najwyższy majątek).
- Odblokowania (mediana dnia): pole (poz. 7) ok. 41. dnia, ciągnik (poz. 8) ok. 52., obora (poz. 9) ok. 64., chlewik (poz. 10) ok. 86.
  Pole pojawia się więc pod koniec 1. roku, a obora i chlewik w 2. roku – kury dalej są „szkołą” gry.
- Udział gałęzi w przychodzie w 3. roku: rolnik – pole ok. 30%; oborowy – obora ok. 15–20% (ok. 300 l mleka rocznie z 2 krów);
  mieszany – obora (mleko + tuczniki) ok. 40%. Reszta to nadal jajka i zamówienia.
- Plony rolnika w 3. roku (mediana jednego przebiegu, ok. 20 zagonów): pszenica ok. 260 kg, jęczmień ok. 120 kg, ziemniaki ok. 125 kg, kapusta ok. 80 szt.
- Akcje na dzień w 2. roku: 5,3–7. Boty grają bardzo „oszczędnie” (jedno polecenie obejmuje kilka zagonów naraz), więc człowiek wykona ich więcej.
  Kilku pomocników nie podnosi liczby akcji w nieskończoność – każdy pomocnik ma płacę i limit zależny od poziomu.
- Bankructwa: 0 na 12 u wszystkich – po etapie 4 boty mają więcej majątku w budynkach i maszynach.

### Co zmieniono w liczbach w etapie 4 i dlaczego

- Ceny budynków, maszyn i krów przeskalowane do skali gospodarstwa z kurami (ok. 300 zł przychodu na rok w 1. roku):
  obora 160 zł, chlewik 100 zł, stary ciągnik 380 zł, krowa holsztyńska 120 zł. Inwestycja zwraca się w ok. 1–1,5 pory roku.
- Tucznik w skupie 0,9 zł/kg, świnia je 2,5 kg paszy dziennie – przy 0,7 zł i 3 kg tucz był na minusie.
- Ziemniaki 0,16 zł, kapusta 0,2 zł w skupie w miasteczku – warzywa mają sens także bez targu.
- Chwasty rosną wolniej (0,03 dziennie, +0,015 po deszczu), bo wcześniej zjadały połowę plonu.
- Boty trzymają ok. 3-dniowy zapas siana dla krów (wcześniej krowy bywały głodne i nie dawały mleka).
- Grażyna sprzedaje jajka na targu nieco taniej (×1,08 zamiast ×1,12 ceny) – po dojściu obory jej przewaga rosła do 67–83% przebiegów.

### Wydajność (F9 → „Rozbudowane gospodarstwo”)

Test: 30–40 kur, 10 krów, 10 świń, 36 zagonów z uprawami, ciągnik w pracy, boty z własnymi polami.
Cała scena rysuje się w ok. 55–70 wywołaniach rysowania (sama wieś bez pola – ok. 290 przy bliskiej kamerze, bo kury i ludziki są osobno).
Rośliny, trawa łąk, chwasty i siano to instancje (kilka wywołań na całą wieś), przebudowywane tylko, gdy zmieni się stan zagonu;
krowa i świnia to po 7 scalonych części; zwierzęta daleko od kamery nie są animowane. Pomiar FPS w kontenerze (grafika programowa) nic nie mówi –
na zwykłym komputerze warto sprawdzić licznikiem FPS przeglądarki.

### Co warto obserwować w etapie 5

- Przy grze „agresywnej” Grażyna nadal wygrywa 58% – to zamierzone (zbijanie ceny ma się nie opłacać).
- Pole i obora rozkręcają się dopiero w 2.–3. roku – przy kredycie (etap 5) gracz mógłby zainwestować wcześniej; trzeba wtedy sprawdzić, czy kury nie staną się zbędne.
- Hodowca nadal awansuje wolniej (poz. 7 ok. 56. dnia) – to zamierzone, jak w etapie 3.

---

# Etap 3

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
