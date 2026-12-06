# Balans – etapy 3, 4, 4.1, 5 i 5.1 (wartości i uzasadnienie)

## Etap 5.1: automatyzacja i rynek (50 przebiegów)

Polecenie: `npm run sim -- --start all --scenario all --runs 50` oraz `npm run sim -- --worlds 200`.

### Starty

| Start | Majątek (mediana) | Średni | Poziom 5 (dzień) | Poziom na koniec | Akcje/dzień w 1. tyg. | Wygrane z botami | Udział miodu | Bankructwa |
|---|---|---|---|---|---|---|---|---|
| Kurnik | 463 zł | 461 zł | 9 | 8 | 4,3 | 32% | 0% | 0 |
| Ogródek i króliki | 490 zł | 491 zł | 8 | 8 | 6,6 | 46% | 0% | 0 |
| Świnka | 521 zł | 523 zł | 16 | 6 | 6,0 | 50% | 0% | 0 |
| Pasieka | 469 zł | 480 zł | 14 | 6 | 4,7 | 32% | 68% | 0 |

- Średni majątek 489 zł – każdy start w ±25% (366–611 zł). ✅ Wygrane z botami 32–50% (cel 25–60%, żaden bot nie wygrywa częściej niż 60%). ✅
- Co najmniej 4 akcje dziennie w 1. tygodniu (4,3–6,6). ✅ `--worlds 200`: 0 z 800 przebiegów bez poziomu 5 w pierwszym roku. ✅
- Gracz wszechstronny (Kurnik, `allround`, 120 dni): miód 2% przychodów (cel < 40%), majątek 1466 zł.

### Rutyna i decyzje (gracz wszechstronny, 3 lata)

| Rok | Rutyna | Rutynowych akcji dziennie | Decyzji dziennie |
|---|---|---|---|
| 1 | 25% | 1,2 | 3,6 |
| 2 | **27%** | 1,7 | 4,4 |
| 3 | 38% | 3,0 | 4,9 |

- Cel: w 2. roku rutyna < 30% i decyzji dziennie nie mniej niż w 1. roku – spełniony. ✅
- Rutyna = ręczne czynności (zbieranie, karmienie, pojenie, sprzątanie, dojenie, podlewanie, pielenie, przegląd uli, obchód – lista
  w `automation.json → routine.commands`). Akcje pomocnika, automatów i pojedyncze czynności w obchodzie się nie liczą, obchód liczy się jako jedna akcja.
- Najczęstsza rutyna w 2. roku: 🚶 Obchód (ok. 1,5 dziennie), prace polowe (podlewanie/pielenie), przegląd uli.
  W 3. roku rutyna rośnie (38%), bo gospodarstwo jest większe (więcej uli i zagonów), a bot nie zatrudnia pomocnika – gracz, który go zatrudni, zejdzie niżej.
- Raport pokazuje 6 najczęstszych czynności rutynowych (`farm.actions.byYear[rok].types`); gracz widzi to samo w Statystykach → Ogólne → „Rutyna i decyzje”.

### Scenariusze

| Scenariusz | Wygrane | Kłosy (średnio z wygranych) | Dzień końca (mediana) | Najczęstsza porażka |
|---|---|---|---|---|
| Spadek po dziadku | 66% | 1,6 | 31 | nie zapłacona rata (17) |
| Z miasta na wieś | 48% | 1,5 | 71 | koniec czasu – reputacja < 80 (26) |
| Zima stulecia | 60% | 1,0 | 11 | strata zwierzęcia (20) |
| Królowa dożynek | 58% | 1,5 | 64 | koniec czasu – miód / dynia (21) |
| Pszczelarz z pasją | 56% | 2,0 | 27 | koniec czasu – 6 miodów w Księdze (22) |

Cel 40–80% (Zima 25–60%) – wszystkie w normie. ✅

### Sprzęt automatyzujący (`automation.json → devices`)

| Urządzenie | Miejsce | Cena | Opłata dziennie |
|---|---|---|---|
| 🌾 Karmnik automatyczny | Kurnik | 45 zł | – |
| 🚰 Poidło z zaworem | Kurnik | 30 zł | 0,15 zł |
| 🥚 Taśma na jajka | Kurnik | 80 zł | 0,2 zł |
| 🪵 Podłoga rusztowa | Kurnik | 55 zł | – |
| 🌾 Paśnik | Króliki | 20 zł | – |
| 🚰 Poidło smoczkowe | Króliki | 15 zł | 0,05 zł |
| 🧹 Wysuwana kuweta | Króliki | 20 zł | – |
| 🌾 Paśnik zasypowy | Świnie | 50 zł | – |
| 🚰 Poidło dla świń | Świnie | 25 zł | 0,1 zł |
| 🪵 Ruszt | Świnie | 60 zł | – |
| 🚰 Poidła miskowe | Obora | 40 zł | 0,15 zł |
| 🚜 Wóz paszowy | Obora | 180 zł | 0,6 zł |
| 🥛 Dojarka przewodowa | Obora | 260 zł | 0,5 zł |
| 🧹 Zgarniacz obornika | Obora | 120 zł | 0,2 zł |
| 💧 Linia kroplująca | Ogródek | 70 zł | 0,2 zł |
| 🍂 Ściółkowanie | Ogródek | 25 zł | – |
| 💦 Deszczownia | Pole | 240 zł | 0,8 zł |
| 🍯 Podkarmiaczki | Pasieka | 40 zł | – |
| 🚰 Poidło z pływakiem | Pasieka | 20 zł | 0,05 zł |
| 🕸️ Siatka antyrojowa | Pasieka | 60 zł | – |

- Każde urządzenie odblokowuje szczebel drzewka rozwoju (np. poidło z zaworem – Drób 2, taśma na jajka – Drób 4, dojarka przewodowa – Krowy 4).
- Opłata dzienna (prąd, woda, paliwo) jest mała, ale odczuwalna przy kilku automatach – w Finansach jako wydatek „Prąd”. W rankingu majątku urządzenie liczy się za połowę ceny (`ranking.js`).
- Boty kupują jedno urządzenie dziennie, gdy mają w kieszeni `automationCashFactor` × cenę (domyślnie 4; gracz wszechstronny – 2).
  Przy 4 bot wszechstronny miał 33% rutyny w 2. roku (zbyt późno kupował automaty), przy 2 – 27%, ale majątek spadł z ok. 1850 do 1470 zł:
  automatyzacja kosztuje, za to zwalnia czas na decyzje.

### Pomocnicy (`balance.json → helper`)

- Godziny: rano 7–13 i po południu 13–19 (dniówka × 0,6), cały dzień 7–19 (× 1). Pracuje połowę czasu (`workShare` 0,5) – reszta to dojścia i przerwy.
- Minuty na zadanie (dzielone przez 0,5 + umiejętność): jajka 8, karmienie 10, woda 6, sprzątanie 25, resztki od sąsiadów 30, dojenie 5/krowę,
  podlewanie ogródka 3/grządkę, pasieka 12/ul. Automat w miejscu zdejmuje zadanie z rewiru (pasek obciążenia w oknie pomocnika).
- Pośrednik (gdy nie ma pomocnika) bierze 10% od automatycznej sprzedaży do skupu i 2 zł za dzień targowy, w którym coś za gracza wystawi.

### Co się zmieniło w liczbach i dlaczego

- **Premie startów** (`starts.json → cashBonus`): Ogródek 210 → 200 zł, Pasieka −40 → −65 zł. Po skupie wszystkiego i targu dla każdego towaru
  ogródek i pasieka łatwiej sprzedają warzywa, owoce i miód – na 12 przebiegach wygrywały z botami w 67% i 75%. Ogródek jest bardzo czuły
  na premię (150 zł → 5% wygranych, 185 zł → 16%, 200 zł → 46%): za mało gotówki opóźnia klatkę i szklarnię o kilka dni.
- **Zima stulecia**: 20 → 14 zł na start (było 62% wygranych, cel ≤ 60%). Straty to zdarzenia losowe (lis przy kurach, choroba i mróz u królików) –
  mniej paszy czy siana prawie nic nie zmieniało, bo bot dokupuje zapasy.
- **Skup** płaci 50–70% ceny targowej (`items.json → trade.skup`), zwierzęta – wg `trade.beastSkup`. Każdy z 41 towarów i każde zwierzę ma cenę skupu
  (test `tests/trade.test.js`).

### Odstępstwa i uproszczenia (etap 5.1)

- Rutyna w raporcie jest mierzona na graczu-bocie wszechstronnym bez pomocnika (bot z pomocnikiem w tej strategii biednieje – dniówka zjada zysk
  małego gospodarstwa w 1. roku); w grze gracz może zejść niżej, zatrudniając pomocnika.
- Obchód nie wymaga chodzenia – to jedno polecenie (jak „obejście gospodarstwa” rano). Pomocnik chodzi po mapie tylko w widoku (symulacja liczy minuty).
- Zima stulecia jest na górnej granicy (60%) – wynik zależy głównie od losowych zdarzeń, a nie od zapasów.


## Etap 5: starty i scenariusze (50 przebiegów)

Polecenie: `npm run sim -- --start all --scenario all --runs 50` (starty: 40 dni, gracz-bot z profilem startu przeciw Heńkowi i Grażynie).

### Starty

| Start | Majątek (mediana) | Średni | Poziom 5 (dzień) | Poziom na koniec | Akcje/dzień w 1. tyg. | Wygrane z botami | Udział miodu | Bankructwa |
|---|---|---|---|---|---|---|---|---|
| Kurnik | 490 zł | 483 zł | 9 | 8 | 6,1 | 32% | 0% | 0 |
| Ogródek i króliki | 519 zł | 524 zł | 9 | 7 | 6,6 | 56% | 0% | 0 |
| Świnka | 538 zł | 547 zł | 16 | 6 | 6,0 | 52% | 0% | 0 |
| Pasieka | 491 zł | 496 zł | 16 | 6 | 6,0 | 34% | 73% | 0 |

- Średni majątek wszystkich startów 513 zł – każdy start mieści się w ±25% (384–641 zł). ✅
- Każdy start ma co najmniej 4 akcje dziennie w pierwszym tygodniu (6,0–6,6). ✅
- Wygrane z botami 32–56% (cel 25–60%). ✅
- Gracz wszechstronny (start Kurnik, profil `allround`, 120 dni): miód to 4% przychodów (cel < 40%) – miód nie „zjada” gry.
  Pasieka ma 73% przychodu z miodu, ale to jej specjalność i raport jej z tego celu nie rozlicza.
- `--worlds 200` (200 kodów wsi × 4 starty): 0 z 800 przebiegów bez poziomu 5 w pierwszym roku. ✅

### Scenariusze

| Scenariusz | Wygrane | Kłosy (średnio z wygranych) | Dzień końca (mediana) | Najczęstsza porażka |
|---|---|---|---|---|
| Spadek po dziadku | 58% | 1,8 | 31 | nie zapłacona rata (21) |
| Z miasta na wieś | 70% | 1,8 | 62 | koniec czasu – reputacja < 80 (15) |
| Zima stulecia | 52% | 1,3 | 11 | strata zwierzęcia (24) |
| Królowa dożynek | 54% | 1,7 | 64 | koniec czasu – dynia lub miód (23) |
| Pszczelarz z pasją | 68% | 2,0 | 25 | koniec czasu – 6 miodów w Księdze (16) |

Cel 40–80% (Zima 25–60%) – wszystkie scenariusze w normie. ✅

### Co się zmieniło w liczbach i dlaczego

- **Premia gotówki startu** (`starts.json → cashBonus`): Kurnik +20 zł, Ogródek +210 zł, Świnka 0, Pasieka −40 zł.
  Ogródek bez premii był najbiedniejszy (grządki dają plon dopiero po kilku dniach), Pasieka z pełną gotówką wygrywała ~70%.
  Uwaga: boty z tym samym startem (Heniek – Świnka/Kurnik, Grażyna – Kurnik/Pasieka) też dostają tę premię.
- **Boty mocniejsze** (`ai.json → startCash`: Heniek 70 zł, Grażyna 90 zł): Świnka wygrywała z nimi w 94% przebiegów.
- **Zamówienia gałęzi** (28 nowych wzorów w `orders.json`, `targetActive` 4): każda gałąź ma 5–8 zamówień;
  żywe króliki i tuczniki (`fattenerMinWeight` 0,9 wagi docelowej) – inaczej ogródek, króliki i sad nie miały komu sprzedać nadwyżek.
- **Konewka** (`crops.json → garden.noCanWaterFactor` 2): podlewanie bez konewki trwa dwa razy dłużej – boty i gracz ją kupują, ale nie jest wymagana.
- **Scenariusze**: Miasto – 70 dni i reputacja 80 (było 90 – przy 90 wygrywało 44%); Pszczelarz – 20 słoików;
  Dożynki – 2 ule na start (bez nich konkurs miodu był prawie nie do wygrania); kod Miasta `MASTA2` (litera O jest w kodach zamieniana).
- **Generator świata**: lipa w lecie waga 0,9 – wsie bez lipy i akacji nie dawały 6 rodzajów miodu w Pszczelarzu.

### Odstępstwa i uproszczenia

- Raport startów trwa 40 dni (jeden rok), scenariusze – do swojego końca; Pasieka nie jest liczona do limitu udziału miodu.
- **Stary raport strategii z etapu 4** (`npm run sim -- --runs 20 --strategy all`, 3 lata, start Kurnik, stare boty „legacy”) nie spełnia już celów etapu 4.1:
  Heniek wygrywa z graczem-botem rolnikiem, oborowym i mieszanym w 80–85% przebiegów (majątek Heńka ok. 1300 zł, gracza 500–630 zł),
  a gracz „ostrożny” wygrywa w ok. 75%. Powód: drzewko rozwoju zastąpiło drabinę poziomów – pole (`garden3`) i obora (`dairy1`) kosztują teraz
  szczeble i złotówki (razem ok. 240–340 zł), więc obora staje dopiero w 3. roku, a Heniek od początku ma świnkę i resztki od sąsiadów (`pigs1` za 0 zł).
  W etapie 5 poprawiono przy okazji błędy botów, które to pogłębiały: prace polowe nie dotykają już grządek ogródka, grządki i szklarnia nie zajmują
  miejsca przeznaczonego na oborę (`gardenBedsMax`), zagony na podwórku czekają na budynki z kolejki profilu, a szczeble drzewka czekają, gdy bot
  odkłada na inwestycję (`rungsAfterInvest`). Pełne wyrównanie strategii „pole i obora” do drzewka – w etapie 6 (razem z kredytem, który pozwoli zainwestować wcześniej).
- Domyślne `npm run sim` (1 przebieg, ziarno 1) ostrzega, że gracz „ostrożny” ma poziom 7 już w 23. dniu – na 20 przebiegach mediana to dzień 27–42 (w normie), więc to przypadek jednego ziarna.
- Zima stulecia jest krótka: zaczyna się zimą i kończy z nadejściem wiosny (mediana 11. dnia). Przegrane to głównie utrata zwierzęcia w mrozy.

## Etap 4.1: 50 przebiegów na strategię

Raport: `npm run sim -- --runs 50 --strategy all` (7 strategii × 50 przebiegów = 350 gier po 3 lata, trudność Normalna).
Cały raport liczy się ok. **4 minuty** (ok. 0,7 s na 3 lata gry), więc symulacji nie trzeba było przyspieszać.

| Strategia gracza-bota | 1. miejsce gracz / Heniek / Grażyna po 3 latach | Majątek gracza (mediana) | Polecenia na dzień w 2. roku | Kliknięcia „jak żywy gracz” w 2. roku |
| --- | --- | --- | --- | --- |
| ostrożna | 28% / 28% / 44% | 889 zł | 6,38 | 6,38 |
| agresywna | 24% / 38% / 38% | 772 zł | 6,05 | 6,05 |
| hodowca | 48% / 16% / 36% | 1017 zł | 6,80 | 6,80 |
| zamówieniowiec | 52% / 18% / 30% | 950 zł | 6,81 | 6,81 |
| rolnik | 48% / 14% / 38% | 929 zł | 6,21 | 6,21 |
| oborowy | 42% / 18% / 40% | 950 zł | 6,34 | 6,34 |
| **mieszany** | **54%** / 16% / 30% | **1074 zł** | 6,04 | 6,04 |

Cele z założeń etapu 4.1 – **spełnione** (raport kończy się „✅ Brak ostrzeżeń balansu”):
- każda strategia wygrywa w 15–55% przebiegów (24–54%);
- mieszana jest lekko najlepsza (54% wygranych i najwyższy majątek);
- żaden bot nie wygrywa częściej niż w 55% przebiegów (najwięcej: Grażyna 44% przy grze „ostrożnej”);
- akcji w 2. roku jest co najmniej 6 dziennie u każdej strategii (6,04–6,81);
- bankructwa gracza: 0 na 350; Heniek bankrutuje w 0–8% przebiegów (zamierzone – to „tani” gospodarz).

### Jak liczymy akcje

- **Polecenia** – każde udane polecenie gracza-bota (bez pracy pomocników i maszyn).
- **Kliknięcia „jak żywy gracz”** – to samo, ale polecenie rozbite tak, jak robi się to w oknach gry: każdy zaznaczony zagon osobno,
  „+1 worek” do karmnika osobno („do pełna” – jedno kliknięcie), pasza w sklepie przyciskami „Kup 1 worek” / „Kup 5 worków”.
- Sprawdzenie wykazało, że **obie liczby są równe**: boty już teraz wydają polecenia pojedynczo (każdy kurnik, każdy zagon, każdy budynek osobno),
  więc nie zaniżały liczby akcji przez grupowanie. Wcześniejsze „za mało akcji” brało się z tego, że hodowca i oborowy zaglądali do kurnika tylko 2 razy dziennie.

### Co zmieniono w liczbach i dlaczego

| Zmiana | Przed → po | Dlaczego |
| --- | --- | --- |
| Skup w miasteczku | pszenica 0,50 → 0,55 zł/kg, jęczmień 0,42 → 0,46, ziemniaki 0,16 → 0,18, kapusta 0,20 → 0,23, tucznik 0,9 → 1,0 zł/kg | pole i chlewik dawały za mało, żeby mieszana strategia była najlepsza |
| Zlewnia mleka | 0,50 → 0,60 zł/l | jw. – obora zwracała się dopiero w 3. roku |
| Awans rzadkości przy wylęgu | 10% / 8% / 7% → 8% / 5% / 5% | przy 50 przebiegach hodowca wygrywał 70% (przy 12 przebiegach wyglądało to na 50%) |
| Zamówienia na jajka | mnożnik ceny: sernik 1,25 → 1,15, piekarnia/święconka/Wigilia 1,15 → 1,08, piknik 1,35 → 1,25 | „zamówieniowiec” wygrywał 68% – jajka na zamówienie były dużo lepsze od targu |
| Grażyna – zamówienia | 0,5 → 0,65 | konkuruje o zamówienia, więc samo branie wszystkich zamówień już nie wystarcza |
| Heniek – staranność | pomija paszę 35% → 15%, dba o wodę i porządek 85% → 97% | Heniek prawie nigdy nie wygrywał (6–16%), więc każda strategia gracza wygrywała za łatwo |
| Gracz-bot agresywny | cena ×0,80 → ×0,88, minimum ×0,60 → ×0,72, szczepi, zamówienia 0,4 → 0,5 | wygrywał 2–8% (Grażyna wygrywała wtedy > 55%); dalej zbija cenę, ale nie „do zera” |
| Gracz-bot hodowca | zagląda do kurnika 3 razy dziennie (najpierw wybiera jajka do wylęgu, potem zbiera), sprzedaje stare kury, przyjmuje wszystkie zamówienia | gra jak żywy hodowca; wcześniej tylko 5,4 akcji dziennie |
| Gracz-bot oborowy | zagląda do kurnika 3 razy dziennie | 5,9 → 6,3 akcji dziennie |

### Co warto obserwować w etapie 5

- Pole i obora dalej dają w 3. roku mniejszą część przychodu (rolnik: pole ok. 30%; oborowy: obora ok. 12%) – boty inwestują ostrożnie, bo ziemia i budynki są drogie,
  a majątek „siedzi” w budynkach. Kredyt w etapie 5 pozwoli zainwestować wcześniej – wtedy trzeba ponownie sprawdzić, czy kury nie staną się zbędne.
- Różnice między strategiami są małe (24–54%), więc pojedyncze przebiegi bywają bardzo różne – zawsze oceniać na 50 przebiegach.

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
