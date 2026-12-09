#let dane = json("zbiory_danych/breast_cancer_wisconsin/output/results.json")
#let drugi_zbior = json("zbiory_danych/dry_bean/output/results.json")

#set page(margin: (x: 1.8cm, y: 1.8cm))
#set text(font: "Liberation Sans", size: 10pt, lang: "pl")
#set par(justify: false)
#set heading(numbering: "1.")
#show raw.where(block: false): set text(font: "Liberation Mono", size: 9pt)
#show raw.where(block: true): set text(font: "Liberation Mono", size: 8pt)
#show raw.where(block: true): it => block(
  fill: luma(245), inset: 8pt, radius: 2pt, width: 100%, breakable: false, it,
)
#show table.cell.where(y: 0): set text(weight: "bold")
#set table(stroke: 0.6pt + gray)

#align(center)[
  #strong[POLITECHNIKA ŚWIĘTOKRZYSKA] \
  #strong[Wydział Elektrotechniki, Automatyki i Informatyki]
]

#line(length: 100%)

#table(
  columns: (1fr, 1fr),
  align: center,
  table.cell(colspan: 2)[#strong[Analiza i wizualizacja danych]],
  table.cell(colspan: 2)[#strong[Temat 5:] Selekcja cech i klasyfikacja danych numerycznych z zastosowaniem wybranego klasyfikatora.],
  [#strong[Autor:] \ xxx],
  [#strong[Grupa:] \ yyy],
)

#v(0.3em)
#text(size: 13pt, weight: "bold")[Breast Cancer Wisconsin (Diagnostic) -- sprawozdanie z analizy eksploracyjnej danych]

#line(length: 100%, stroke: 0.6pt)

#let cechy(model, metoda, liczba) = dane.porownanie_liczby_cech.find(wiersz => (
  wiersz.model == model and wiersz.metoda_selekcji == metoda and wiersz.liczba_cech == liczba
))
#let parametr(model, nazwa, wartosc) = dane.porownanie_parametrow.find(wiersz => (
  wiersz.model == model and wiersz.parametr == nazwa and wiersz.wartosc == wartosc
))
#let wszystkie_cechy(zbior, model) = zbior.porownanie_liczby_cech.find(wiersz => (
  wiersz.model == model and wiersz.metoda_selekcji == "wszystkie cechy"
))
#let wynik(metryka) = [#metryka.srednia ± #metryka.odchylenie]
#let wiersze_anova = dane.porownanie_liczby_cech.filter(wiersz => (
  wiersz.model == "MLP" and wiersz.metoda_selekcji == "ANOVA"
))
#let liczby_cech = wiersze_anova.map(wiersz => wiersz.liczba_cech)
#let nazwy_w_rankingu = dane.ranking_cech_anova.map(pozycja => pozycja.cecha)
#let usuniete_cechy = nazwy_w_rankingu.filter(cecha => cecha not in dane.cechy_po_filtrze_korelacji)
#let liczba_czesci = int(dane.ustawienia.liczba_czesci_walidacji)
#let wielkosc_czesci = calc.quo(int(dane.liczba_rekordow_uczacych), liczba_czesci)
#let mlp = dane.ustawienia.mlp
#let las = dane.ustawienia.random_forest

#let tabela_cech(model) = table(
  columns: 7,
  align: (left, center) + (right,) * 5,
  inset: 4pt,
  [metoda selekcji], [liczba cech], [accuracy], [precision], [recall], [F1], [czas [s]],
  ..for wiersz in dane.porownanie_liczby_cech.filter(wiersz => wiersz.model == model) {
    (
      [#wiersz.metoda_selekcji], [#wiersz.liczba_cech], wynik(wiersz.accuracy),
      wynik(wiersz.precision), wynik(wiersz.recall), wynik(wiersz.f1),
      wynik(wiersz.czas_uczenia_s),
    )
  },
)

#let tabela_parametrow(model) = table(
  columns: 5,
  align: (left, left, right, right, right),
  inset: 4pt,
  [parametr], [wartość], [accuracy], [F1], [czas [s]],
  ..for wiersz in dane.porownanie_parametrow.filter(wiersz => wiersz.model == model) {
    (
      [#wiersz.parametr], [#wiersz.wartosc], wynik(wiersz.accuracy), wynik(wiersz.f1),
      wynik(wiersz.czas_uczenia_s),
    )
  },
)

#let tabela_rankingu(poczatek, koniec) = table(
  columns: 4,
  align: (right, left, right, center),
  inset: 3.5pt,
  [nr], [cecha], [F], [po filtrze],
  ..for (numer, pozycja) in dane.ranking_cech_anova.enumerate(start: 1).slice(poczatek, koniec) {
    (
      [#numer], [#pozycja.cecha], [#pozycja.f],
      if pozycja.cecha in dane.cechy_po_filtrze_korelacji [tak] else [--],
    )
  },
)

= Cel i zakres

- Cel: nauczyć dwa klasyfikatory -- sieć neuronową MLP (`MLPClassifier`) i las losowy
  (`RandomForestClassifier`) -- rozpoznawania rodzaju guza: B (łagodny) lub M (złośliwy) na
  podstawie #dane.liczba_cech cech liczbowych. Drugi cel to sprawdzenie, czy uczenie na wybranych
  cechach (selekcja cech) daje inny wynik niż uczenie na wszystkich cechach.
- Zakres: moduł przetwarzania danych i moduł uczenia -- przygotowanie danych, selekcja cech,
  uczenie z walidacją krzyżową, wykresy błędu uczenia, metryki, czas uczenia i wpływ wybranych
  parametrów modeli.
- Testowanie na zbiorze testowym nie należy do tego etapu: zbiór testowy jest odłożony i program
  go nie używa.

= Dane w skrócie

- Zbiór: #dane.nazwa_zbioru, #dane.liczba_rekordow rekordów, #dane.liczba_cech cech liczbowych,
  klasy (kolumna `diagnosis`): #dane.klasy.join(", ").
- Program pomija kolumnę `id` (numer próbki, a nie pomiar) i usuwa powtórzone wiersze (w tym
  zbiorze: #dane.usuniete_duplikaty).
- Do nauki: #dane.liczba_rekordow_uczacych rekordów, odłożone do testu:
  #dane.liczba_rekordow_testowych rekordów.
- Znaczenie cech i ich statystyki opisowe są w sprawozdaniu z analizy statystycznej.

= Program

- Język Python; biblioteki: scikit-learn (podział danych, standaryzacja, selekcja cech, modele,
  metryki), pandas i numpy (dane), matplotlib (wykresy).
- Wszystkie parametry są w pliku `ustawienia.toml`. Program uruchamia polecenie
  `task eksploracyjna`.
- Wyniki trafiają do katalogu `zbiory_danych/breast_cancer_wisconsin/output/`: wykresy PNG oraz plik
  `results.json`, z którego pochodzą wszystkie liczby w tym sprawozdaniu.

#figure(
  table(
    columns: (auto, 1fr),
    [plik], [zadanie],
    [`src/przetwarzanie_danych.py`], [moduł przetwarzania danych: wczytanie, usunięcie duplikatów,
      kodowanie klas, podział danych, standaryzacja, selekcja cech],
    [`src/uczenie_modeli.py`], [moduł uczenia: pętle uczenia MLP i Random Forest, metryki, pomiar
      czasu uczenia],
    [`src/wykresy_uczenia.py`], [wykresy krzywych uczenia i porównań],
    [`src/analiza_eksploracyjna.py`], [uruchamia wszystkie warianty uczenia i zapisuje wyniki],
    [`src/ustawienia.py`], [wczytuje parametry z pliku `ustawienia.toml` i sprawdza ich poprawność],
  ),
  caption: [Pliki programu.],
)

= Przetwarzanie danych

+ Wczytanie danych i usunięcie powtórzonych wierszy.
+ Kodowanie klas: `LabelEncoder` zamienia nazwy klas na liczby:
  #dane.klasy.enumerate().map(((numer, klasa)) => [#klasa → #numer]).join(", "). Przy dwóch
  klasach jest to kodowanie binarne (0/1).
+ Odłożenie zbioru testowego: `train_test_split` odkłada #dane.liczba_rekordow_testowych rekordów
  (część #dane.ustawienia.czesc_testowa danych) z zachowaniem proporcji klas (`stratify`).
+ Walidacja krzyżowa: pozostałe #dane.liczba_rekordow_uczacych rekordów `StratifiedKFold` dzieli
  na #liczba_czesci części po ok. #wielkosc_czesci rekordów, z zachowaniem proporcji klas w każdej
  części. Każdy wariant modelu jest uczony #liczba_czesci razy: za każdym razem inna część jest
  danymi walidującymi, a pozostałe są danymi uczącymi.
+ Standaryzacja z-score (`StandardScaler`): średnia i odchylenie standardowe każdej cechy są
  liczone tylko z danych uczących danej części, a dane walidujące są przekształcane tymi samymi
  wartościami. Po standaryzacji cechy mają średnią 0 i odchylenie 1, więc cechy o dużych
  wartościach (np. `area_mean`) nie dominują nad cechami o małych wartościach.
+ Selekcja cech -- także tylko na danych uczących danej części.

Wszystkie losowe operacje (podział danych, kolejność rekordów, początkowe wagi sieci, losowanie
w lesie) używają tego samego ziarna `seed = `#dane.ustawienia.seed. Dzięki temu wyniki są
powtarzalne, a oba modele są uczone i oceniane na tych samych częściach danych.

```python
def prepare_fold(
    dataset: PreparedDataset, fold_indices: FoldIndices, selection: FeatureSelection
) -> FoldData:
    train_features = dataset.train_features[fold_indices.train_indices]
    train_labels = dataset.train_labels[fold_indices.train_indices]
    validation_features = dataset.train_features[fold_indices.validation_indices]
    validation_labels = dataset.train_labels[fold_indices.validation_indices]

    scaler = StandardScaler()
    train_scaled = scaler.fit_transform(train_features)
    validation_scaled = scaler.transform(validation_features)

    selected_indices = select_feature_indices(train_scaled, train_labels, selection)
    return FoldData(
        train_features=train_scaled[:, selected_indices],
        train_labels=train_labels,
        validation_features=validation_scaled[:, selected_indices],
        validation_labels=validation_labels,
    )
```

- `fit_transform` liczy średnią i odchylenie z danych uczących i od razu je przekształca;
  `transform` używa tych samych wartości dla danych walidujących.
- Selekcja cech dostaje tylko dane uczące, a wybrane kolumny są potem brane z obu zbiorów.

== Selekcja cech

Program porównuje trzy warianty:
- *wszystkie cechy* -- #dane.liczba_cech cech;
- *ANOVA* -- dla każdej cechy osobno liczony jest test ANOVA F (`f_classif`). Duże F oznacza, że
  średnie wartości cechy w klasach B i M bardzo się różnią w porównaniu z rozrzutem wewnątrz klas,
  czyli cecha dobrze rozdziela klasy. Program bierze $k$ cech o największym F;
- *ANOVA + filtr korelacji* -- program idzie po rankingu ANOVA od najlepszej cechy i pomija cechę,
  której korelacja Pearsona (wartość bezwzględna) z którąkolwiek cechą już wybraną wynosi co
  najmniej #dane.ustawienia.prog_korelacji. Następnie bierze $k$ pierwszych pozostałych cech.

Sprawdzane liczby cech: $k$ = #liczby_cech.join(", "). ANOVA ocenia każdą cechę osobno, więc może
wybrać kilka cech niosących prawie tę samą informację. Filtr korelacji zostawia z takiej grupy
tylko cechę najwyżej w rankingu.

```python
def remove_correlated_features(
    features: np.ndarray, ranked_indices: list[int], correlation_threshold: float
) -> list[int]:
    correlations = np.abs(np.corrcoef(features, rowvar=False))
    kept_indices: list[int] = []
    for index in ranked_indices:
        is_correlated_with_kept = any(
            correlations[index, kept_index] >= correlation_threshold for kept_index in kept_indices
        )
        if not is_correlated_with_kept:
            kept_indices.append(index)
    return kept_indices
```

#figure(
  text(size: 8.5pt)[
    #grid(
      columns: (1fr, 1fr),
      gutter: 0.8em,
      tabela_rankingu(0, 15),
      tabela_rankingu(15, 30),
    )
  ],
  caption: [Ranking cech testem ANOVA F na wszystkich danych do nauki (#dane.liczba_rekordow_uczacych
    rekordów). "tak" -- cecha zostaje po filtrze korelacji. W walidacji krzyżowej ranking i filtr są
    liczone osobno w każdej części, na jej danych uczących.],
)

- Po filtrze zostaje #dane.cechy_po_filtrze_korelacji.len() z #dane.liczba_cech cech. Usunięte
  cechy: #usuniete_cechy.map(raw).join(", ").
- 7 z 9 usuniętych cech to odmiany promienia, obwodu i powierzchni (`radius`, `perimeter`, `area`),
  czyli trzech miar wielkości jądra komórkowego. Spośród tych cech w wersjach `_mean` i `_worst`
  filtr zostawił tylko `perimeter_worst`.

= Uczenie modeli

== MLP

- Sieć ma jedną warstwę ukrytą z #mlp.liczba_neuronow neuronami. Pozostałe ustawienia są domyślne
  w scikit-learn: funkcja aktywacji ReLU, algorytm uczenia Adam, paczki po 200 rekordów.
- Przy dwóch klasach sieć ma jeden neuron wyjściowy z funkcją logistyczną, który podaje
  prawdopodobieństwo klasy M.
- Jedno wywołanie `partial_fit` to jedna epoka: sieć raz przechodzi przez wszystkie dane uczące
  i poprawia wagi po każdej paczce.
- Po każdej epoce program liczy błąd (log-loss) i trafność (accuracy) na danych uczących
  i walidujących -- z tych punktów powstaje krzywa uczenia.
- Uczenie kończy się po osiągnięciu maksymalnej liczby epok (#mlp.liczba_epok).

```python
def train_mlp_on_fold(
    fold: FoldData,
    settings: MlpSettings,
    class_labels: np.ndarray,
    seed: int,
    record_curve: bool,
) -> FoldResult:
    model = MLPClassifier(
        hidden_layer_sizes=(settings.hidden_neurons,),
        learning_rate_init=settings.learning_rate,
        random_state=seed,
    )
    curve = LearningCurve()
    training_seconds = 0.0
    for epoch in range(1, settings.epochs + 1):
        start_time = time.perf_counter()
        model.partial_fit(fold.train_features, fold.train_labels, classes=class_labels)
        training_seconds += time.perf_counter() - start_time
        if record_curve:
            add_curve_point(curve, epoch, model, fold)

    predicted_labels = model.predict(fold.validation_features)
    metrics = compute_metrics(fold.validation_labels, predicted_labels)
    return FoldResult(curve=curve, metrics=metrics, training_seconds=training_seconds)
```

- `record_curve` decyduje, czy liczyć punkty krzywej uczenia. Program liczy je tylko w wariantach,
  dla których rysuje krzywe (wszystkie cechy i porównanie parametrów); w porównaniu liczby cech
  potrzebny jest tylko wynik końcowy.

== Random Forest

- Las składa się z #las.liczba_drzew drzew decyzyjnych. Każde drzewo uczy się na losowej próbie
  rekordów (losowanie ze zwracaniem -- bootstrap), a przy każdym podziale sprawdza tylko kilka
  losowo wybranych cech: #las.liczba_cech_przy_podziale, czyli $floor(sqrt(30)) = 5$.
- Maksymalna głębokość drzew: `bez_limitu` -- drzewo dzieli dane, dopóki w liściach nie zostaną
  rekordy jednej klasy.
- Prawdopodobieństwo klasy podawane przez las to średnia prawdopodobieństw ze wszystkich drzew. Las
  wybiera klasę o największym prawdopodobieństwie.
- Random Forest nie ma epok ani współczynnika uczenia. Dlatego program buduje las stopniowo
  (`warm_start=True`): w każdym kroku dodaje #las.krok_drzew nowych drzew, a wcześniejsze zostają.
  Po każdym kroku liczy błąd i trafność, więc na osi X krzywej uczenia jest liczba drzew.

```python
def train_random_forest_on_fold(
    fold: FoldData, settings: RandomForestSettings, seed: int, record_curve: bool
) -> FoldResult:
    model = RandomForestClassifier(
        n_estimators=settings.tree_step,
        max_depth=settings.max_depth,
        max_features=settings.max_features,
        warm_start=True,
        random_state=seed,
    )
    curve = LearningCurve()
    training_seconds = 0.0
    for tree_count in range(settings.tree_step, settings.tree_count + 1, settings.tree_step):
        model.set_params(n_estimators=tree_count)
        start_time = time.perf_counter()
        model.fit(fold.train_features, fold.train_labels)
        training_seconds += time.perf_counter() - start_time
        if record_curve:
            add_curve_point(curve, tree_count, model, fold)

    predicted_labels = model.predict(fold.validation_features)
    metrics = compute_metrics(fold.validation_labels, predicted_labels)
    return FoldResult(curve=curve, metrics=metrics, training_seconds=training_seconds)
```

== Parametry

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: (left, right, left),
    [parametr w `ustawienia.toml`], [wartość], [znaczenie],
    [`seed`], [#dane.ustawienia.seed], [ziarno wszystkich losowych operacji],
    [`czesc_testowa`], [#dane.ustawienia.czesc_testowa], [część danych odłożona do testu],
    [`liczba_czesci_walidacji`], [#dane.ustawienia.liczba_czesci_walidacji], [liczba części
      w walidacji krzyżowej],
    [`prog_korelacji`], [#dane.ustawienia.prog_korelacji], [próg $|r|$ w filtrze korelacji],
    [`mlp.liczba_neuronow`], [#mlp.liczba_neuronow], [liczba neuronów w warstwie ukrytej],
    [`mlp.wspolczynnik_uczenia`], [#mlp.wspolczynnik_uczenia], [wielkość kroku, o jaki algorytm
      Adam zmienia wagi],
    [`mlp.liczba_epok`], [#mlp.liczba_epok], [maksymalna liczba epok],
    [`random_forest.liczba_drzew`], [#las.liczba_drzew], [liczba drzew w lesie],
    [`random_forest.krok_drzew`], [#las.krok_drzew], [liczba drzew dodawana w jednym kroku],
    [`random_forest.maksymalna_glebokosc`], [#las.maksymalna_glebokosc], [maksymalna głębokość
      drzewa],
    [`random_forest.liczba_cech_przy_podziale`], [#las.liczba_cech_przy_podziale], [liczba
      losowych cech sprawdzanych przy podziale],
  ),
  caption: [Parametry użyte w sprawozdaniu. Wartości dla MLP i Random Forest są takie same jak
    wartości domyślne w scikit-learn; krok drzew to parametr programu, potrzebny do krzywej uczenia
    lasu.],
)

== Metryki i czas uczenia

- Po zakończeniu uczenia w danej części model przewiduje klasy danych walidujących, a program
  liczy cztery metryki: accuracy, precision, recall i F1. Precision, recall i F1 są liczone osobno
  dla każdej klasy i uśredniane (macro), więc każda klasa liczy się tak samo.
- Wynik wariantu to średnia ± odchylenie standardowe z #liczba_czesci części.
- Krzywe uczenia pokazują log-loss i accuracy po każdej epoce (MLP) lub po każdym kroku drzew
  (Random Forest), uśrednione z #liczba_czesci części.
- Czas uczenia: `time.perf_counter()` mierzy tylko wywołania `partial_fit` i `fit`, bez liczenia
  punktów krzywej. Czas jednej części to suma tych pomiarów, a w tabelach jest średnia
  z #liczba_czesci części.
- Polecenie `task eksploracyjna` ustawia obliczenia na jednym wątku procesora
  (`OMP_NUM_THREADS=1`). Random Forest w scikit-learn domyślnie też używa jednego wątku, więc oba
  modele są mierzone w tych samych warunkach.
- Wzory metryk są w rozdziale "Wzory".

= Wyniki

== Krzywe uczenia (wszystkie cechy, ustawienia z tabeli parametrów)

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_krzywa_uczenia_mlp.png", width: 100%),
  caption: [MLP: błąd (log-loss) i trafność na danych uczących i walidujących w kolejnych epokach.],
)

- Błąd na danych uczących i walidujących szybko maleje przez pierwsze ok. 25 epok, a potem coraz
  wolniej.
- Od ok. 25. epoki błąd na danych uczących jest niższy niż na walidujących -- sieć lepiej zna
  rekordy, na których się uczy. Różnica jest mała, a błąd walidacyjny do końca nie rośnie, więc
  w ciągu #mlp.liczba_epok epok nie widać przeuczenia.
- Trafność na danych walidujących ustala się na ok. 0,97. Wynik końcowy MLP: accuracy
  #wynik(wszystkie_cechy(dane, "MLP").accuracy), F1 #wynik(wszystkie_cechy(dane, "MLP").f1).

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_krzywa_uczenia_rf.png", width: 100%),
  caption: [Random Forest: błąd (log-loss) i trafność na danych uczących i walidujących dla
    rosnącej liczby drzew.],
)

- Na danych uczących trafność wynosi prawie 1 już przy 10 drzewach, a błąd jest bliski 0: drzewa
  bez limitu głębokości dzielą dane, aż zapamiętają rekordy uczące. Błąd nie spada do 0, bo każde
  drzewo uczyło się na losowej próbie i części rekordów nie widziało.
- Dlatego las ocenia się na danych walidujących: błąd spada mniej więcej do 40 drzew (z ok. 0,27
  do ok. 0,12), a dalej się nie zmienia -- kolejne drzewa nie poprawiają wyniku.
- Trafność walidacyjna waha się między ok. 0,95 a 0,967. Każda część walidująca ma tylko ok.
  #wielkosc_czesci rekordów, więc jeden źle rozpoznany rekord zmienia trafność tej części o ok.
  1,1 punktu procentowego -- wahania odpowiadają pojedynczym rekordom.
- Wynik końcowy Random Forest (100 drzew): accuracy
  #wynik(wszystkie_cechy(dane, "Random Forest").accuracy), F1
  #wynik(wszystkie_cechy(dane, "Random Forest").f1).

== Wszystkie cechy a wybrane cechy

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_porownanie_liczby_cech.png", width: 90%),
  caption: [F1 na danych walidujących dla różnej liczby wybranych cech. Punkty -- średnia
    z #liczba_czesci części, pionowe kreski -- odchylenie standardowe, linie przerywane -- wynik na
    wszystkich cechach.],
)

- Żaden wariant z selekcją nie przekroczył wyniku na wszystkich #dane.liczba_cech cechach (linie
  przerywane). Najwyższy wynik z selekcją daje MLP z ANOVA + filtrem korelacji: F1
  #wynik(cechy("MLP", "ANOVA + filtr korelacji", "10").f1) dla 10 cech i
  #wynik(cechy("MLP", "ANOVA + filtr korelacji", "15").f1) dla 15 cech, a na wszystkich cechach
  #wynik(cechy("MLP", "wszystkie cechy", "30").f1). Wariant z 10 cechami używa 3 razy mniej cech,
  a jego wynik jest niższy tylko o 0,007 -- mniej niż odchylenie standardowe.
- Przy 5 cechach oba modele tracą ok. 0,02--0,04 F1 względem wszystkich cech.
- Filtr korelacji pomaga u obu modeli przy 10 i 15 cechach (np. MLP, 10 cech:
  #cechy("MLP", "ANOVA + filtr korelacji", "10").f1.srednia zamiast
  #cechy("MLP", "ANOVA", "10").f1.srednia), a przy 5 cechach wypada nieco gorzej (MLP:
  #cechy("MLP", "ANOVA + filtr korelacji", "5").f1.srednia zamiast
  #cechy("MLP", "ANOVA", "5").f1.srednia). Wśród 10 najlepszych cech według samej ANOVA aż 6 to
  odmiany promienia, obwodu i powierzchni; filtr zostawia z nich tylko `perimeter_worst`, a resztę
  zastępuje cechami niosącymi inną informację.
- Pionowe kreski są duże -- do ok. ±0,04. Wiele różnic między wariantami jest mniejszych niż ten
  rozrzut, bo części walidujące są małe (ok. #wielkosc_czesci rekordów).
- Czas uczenia prawie się nie zmienia (MLP: od #cechy("MLP", "ANOVA", "5").czas_uczenia_s.srednia s
  dla 5 cech do #cechy("MLP", "wszystkie cechy", "30").czas_uczenia_s.srednia s dla wszystkich cech).

#figure(
  text(size: 8.5pt, tabela_cech("MLP")),
  caption: [MLP -- wyniki dla różnych metod selekcji i liczby cech (średnia ± odchylenie
    z #liczba_czesci części).],
)

#figure(
  text(size: 8.5pt, tabela_cech("Random Forest")),
  caption: [Random Forest -- wyniki dla różnych metod selekcji i liczby cech (średnia ± odchylenie
    z #liczba_czesci części).],
)

== Wpływ parametrów

Na każdym wykresie zmienia się jeden parametr, a pozostałe mają wartości z tabeli parametrów.
Modele uczą się na wszystkich cechach. Wykresy pokazują błąd i trafność na danych walidujących
(średnia z #liczba_czesci części).

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_porownanie_mlp_wspolczynnik_uczenia.png",
    width: 100%),
  caption: [MLP -- porównanie współczynnika uczenia.],
)

- 0,0001: krok jest za mały -- błąd maleje bardzo powoli i po #mlp.liczba_epok epokach nadal spada
  (ok. 0,21). Sieć nie zdążyła się nauczyć: F1
  #wynik(parametr("MLP", "współczynnik uczenia", "0,0001").f1).
- 0,001: błąd spada gładko do ok. 0,07; najlepszy wynik: F1
  #wynik(parametr("MLP", "współczynnik uczenia", "0,001").f1).
- 0,01: błąd spada najszybciej i jest najniższy ok. 20. epoki, a potem rośnie (do ok. 0,14), choć
  trafność zostaje na poziomie ok. 0,97. To objaw przeuczenia: sieć coraz mocniej dopasowuje się
  do danych uczących i coraz pewniej podaje także błędne odpowiedzi, a log-loss mocno karze pewne
  błędne odpowiedzi. F1: #wynik(parametr("MLP", "współczynnik uczenia", "0,01").f1).

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_porownanie_mlp_liczba_neuronow.png",
    width: 100%),
  caption: [MLP -- porównanie liczby neuronów w warstwie ukrytej.],
)

- Im więcej neuronów, tym szybciej spada błąd w pierwszych epokach: najszybciej przy 300,
  najwolniej przy 10 neuronach.
- Po #mlp.liczba_epok epokach wyniki są prawie równe: F1
  #parametr("MLP", "liczba neuronów", "10").f1.srednia (10 neuronów),
  #parametr("MLP", "liczba neuronów", "100").f1.srednia (100) i
  #parametr("MLP", "liczba neuronów", "300").f1.srednia (300).
- Więcej neuronów to więcej wag do policzenia, więc czas uczenia rośnie:
  #parametr("MLP", "liczba neuronów", "10").czas_uczenia_s.srednia s,
  #parametr("MLP", "liczba neuronów", "100").czas_uczenia_s.srednia s i
  #parametr("MLP", "liczba neuronów", "300").czas_uczenia_s.srednia s.

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_porownanie_rf_glebokosc.png", width: 100%),
  caption: [Random Forest -- porównanie maksymalnej głębokości drzewa.],
)

- Głębokość 3: drzewa są za płytkie -- od 40 drzew błąd walidacyjny jest najwyższy (ok. 0,14),
  a F1 najniższy: #wynik(parametr("Random Forest", "maksymalna głębokość", "3").f1).
- Głębokość 6 i `bez_limitu` od 40 drzew dają prawie takie same krzywe i prawie równe wyniki (F1
  #parametr("Random Forest", "maksymalna głębokość", "6").f1.srednia i
  #parametr("Random Forest", "maksymalna głębokość", "bez_limitu").f1.srednia) -- na tym zbiorze
  głębokość 6 wystarcza.
- Trafność waha się w wąskim zakresie (ok. 0,95--0,967), czyli o pojedyncze rekordy.

#figure(
  image("zbiory_danych/breast_cancer_wisconsin/output/fig_porownanie_rf_cechy_przy_podziale.png",
    width: 100%),
  caption: [Random Forest -- porównanie liczby losowych cech sprawdzanych przy podziale.],
)

- Wszystkie 30 cech przy każdym podziale: największy błąd (ok. 0,27) i najniższy F1
  (#wynik(parametr("Random Forest", "cechy przy podziale", "wszystkie (30)").f1)). Gdy każde drzewo
  przy każdym podziale wybiera najlepszą spośród wszystkich cech, drzewa są do siebie podobne
  i las traci zaletę uśredniania wielu różnych drzew.
- 1 cecha i pierwiastek (5 cech) dają podobny wynik: F1
  #parametr("Random Forest", "cechy przy podziale", "1").f1.srednia i
  #parametr("Random Forest", "cechy przy podziale", "pierwiastek (5)").f1.srednia.
- Czas rośnie z liczbą sprawdzanych cech:
  #parametr("Random Forest", "cechy przy podziale", "1").czas_uczenia_s.srednia s,
  #parametr("Random Forest", "cechy przy podziale", "pierwiastek (5)").czas_uczenia_s.srednia s i
  #parametr("Random Forest", "cechy przy podziale", "wszystkie (30)").czas_uczenia_s.srednia s.

#figure(
  text(size: 8.5pt, tabela_parametrow("MLP")),
  caption: [MLP -- wyniki dla różnych wartości parametrów (średnia ± odchylenie z #liczba_czesci
    części).],
)

#figure(
  text(size: 8.5pt, tabela_parametrow("Random Forest")),
  caption: [Random Forest -- wyniki dla różnych wartości parametrów (średnia ± odchylenie
    z #liczba_czesci części).],
)

== Czas uczenia

- Jedna część walidacji, wszystkie cechy: MLP
  #wszystkie_cechy(dane, "MLP").czas_uczenia_s.srednia s, Random Forest
  #wszystkie_cechy(dane, "Random Forest").czas_uczenia_s.srednia s -- las uczy się ok. 3 razy
  szybciej.
- Czas MLP zależy głównie od liczby neuronów, a czas lasu -- od liczby cech sprawdzanych przy
  podziale. Głębokość drzew prawie nie zmienia czasu lasu na tym zbiorze
  (#parametr("Random Forest", "maksymalna głębokość", "3").czas_uczenia_s.srednia s,
  #parametr("Random Forest", "maksymalna głębokość", "6").czas_uczenia_s.srednia s i
  #parametr("Random Forest", "maksymalna głębokość", "bez_limitu").czas_uczenia_s.srednia s).
- Zbiór jest mały (liczba rekordów uczących w jednej części: ok.
  #(int(dane.liczba_rekordow_uczacych) - wielkosc_czesci)), więc wszystkie czasy wynoszą najwyżej
  ok.~0,5~s.
- Czasy zależą od komputera, na którym uruchomiono program; porównywać można proporcje między
  wariantami.

== MLP i Random Forest na obu zbiorach danych

#figure(
  table(
    columns: 6,
    align: (left, left, right, right, right, right),
    inset: 4pt,
    [zbiór], [model], [rekordy do nauki], [accuracy], [F1], [czas [s]],
    ..for zbior in (dane, drugi_zbior) {
      for model in ("MLP", "Random Forest") {
        let wiersz = wszystkie_cechy(zbior, model)
        (
          [#zbior.nazwa_zbioru], [#model], [#zbior.liczba_rekordow_uczacych],
          wynik(wiersz.accuracy), wynik(wiersz.f1), wynik(wiersz.czas_uczenia_s),
        )
      }
    },
  ),
  caption: [Oba modele na obu zbiorach (wszystkie cechy, średnia ± odchylenie z #liczba_czesci
    części). Wyniki zbioru Dry Bean pochodzą z tego samego programu.],
)

- Na zbiorze Breast Cancer MLP ma nieco wyższy F1 niż Random Forest, ale różnica jest mniejsza niż
  odchylenia standardowe -- na tym zbiorze oba modele działają porównywalnie.
- Na zbiorze Dry Bean MLP także ma wyższy F1, a odchylenia są tam małe, więc przewaga MLP jest
  wyraźniejsza.
- Random Forest uczy się szybciej na obu zbiorach. Na zbiorze Dry Bean uczenie trwa dłużej, bo ma
  on dużo więcej rekordów.

= Wnioski

- Oba modele dobrze rozpoznają rodzaj guza: F1 na danych walidujących wynosi
  #wszystkie_cechy(dane, "MLP").f1.srednia (MLP) i
  #wszystkie_cechy(dane, "Random Forest").f1.srednia (Random Forest).
- MLP z domyślnymi ustawieniami uczy się stabilnie i bez przeuczenia w #mlp.liczba_epok epokach.
  Za duży współczynnik uczenia (0,01) prowadzi do przeuczenia, a za mały (0,0001) -- do
  niedouczenia w tej samej liczbie epok.
- Random Forest zapamiętuje dane uczące, dlatego liczy się jego wynik na danych walidujących.
  Losowy wybór cech przy podziale poprawia wynik względem sprawdzania wszystkich cech.
- Selekcja cech nie poprawiła wyniku na tym zbiorze, ale 10 cech wybranych metodą ANOVA z filtrem
  korelacji daje wynik zbliżony do wszystkich #dane.liczba_cech cech. Filtr korelacji usuwa
  powtarzające się miary wielkości jądra komórkowego.
- Random Forest uczy się ok. 3 razy szybciej niż MLP; na tym małym zbiorze oba czasy są krótkie.

= Wzory

*Standaryzacja (z-score)* -- $mu$ i $sigma$ liczone z danych uczących danej części:
$ z = (x - mu) / sigma, quad mu = 1/n sum_(i=1)^n x_i, quad sigma = sqrt(1/n sum_(i=1)^n (x_i - mu)^2) $

*Test ANOVA F* -- licznik to rozrzut średnich klas, mianownik to rozrzut wewnątrz klas:
$ F = (1/(K-1) sum_(k=1)^K n_k (overline(x)_k - overline(x))^2) / (1/(n-K) sum_(k=1)^K sum_(i in k) (x_i - overline(x)_k)^2) $

#let cov = math.op("cov")

*Korelacja Pearsona (filtr korelacji)* -- cecha jest pomijana, gdy $|r| >= "0,9"$ dla którejś
cechy już wybranej:
$ r = cov(x, y) / (s_x dot s_y) $

*Neuron warstwy ukrytej (ReLU) i wyjście sieci dla dwóch klas (funkcja logistyczna)* -- $p$ to
prawdopodobieństwo klasy M:
$ h_j = max(0, sum_i w_(j i) z_i + b_j), quad p = 1 / (1 + e^(-(sum_j v_j h_j + c))) $

*Random Forest* -- prawdopodobieństwo klasy $k$ i liczba cech sprawdzanych przy podziale
(u nas $floor(sqrt(30)) = 5$):
$ p_k = 1/T sum_(t=1)^T p_(t k), quad "liczba cech przy podziale" = floor(sqrt(d)) $

*Błąd uczenia (log-loss, entropia krzyżowa):*
$ L = -1/n sum_(i=1)^n sum_(k=1)^K y_(i k) ln p_(i k) $

*Accuracy:*
$ "accuracy" = "liczba poprawnie rozpoznanych rekordów" / n $

*Precision, recall i F1 klasy $k$:*
$ P_k = "TP"_k / ("TP"_k + "FP"_k), quad R_k = "TP"_k / ("TP"_k + "FN"_k), quad
  "F1"_k = (2 dot P_k dot R_k) / (P_k + R_k) $

*Uśrednianie macro:*
$ P = 1/K sum_(k=1)^K P_k, quad R = 1/K sum_(k=1)^K R_k, quad "F1" = 1/K sum_(k=1)^K "F1"_k $

*Średnia i odchylenie standardowe z 5 części walidacji:*
$ overline(m) = 1/5 sum_(j=1)^5 m_j, quad s = sqrt(1/4 sum_(j=1)^5 (m_j - overline(m))^2) $

*Przykład z naszych danych:* F1 MLP na wszystkich cechach =
#wynik(wszystkie_cechy(dane, "MLP").f1) -- średnia F1 z 5 części to
#wszystkie_cechy(dane, "MLP").f1.srednia, a odchylenie standardowe tych 5 wartości to
#wszystkie_cechy(dane, "MLP").f1.odchylenie.

#table(
  columns: (auto, 1fr),
  align: left,
  table.header[*Symbol*][*Znaczenie*],
  [$n$], [liczba rekordów (w danym zbiorze lub danej części)],
  [$x_i$], [wartość cechy dla $i$-tego rekordu],
  [$mu, sigma$], [średnia i odchylenie standardowe cechy na danych uczących],
  [$z$], [wartość cechy po standaryzacji],
  [$K$], [liczba klas (u nas 2: B i M)],
  [$n_k$], [liczba rekordów klasy $k$],
  [$overline(x)_k, overline(x)$], [średnia cechy w klasie $k$ i średnia cechy we wszystkich rekordach],
  [$r$], [współczynnik korelacji Pearsona dwóch cech $x$ i $y$],
  [$cov(x, y), s_x, s_y$], [kowariancja oraz odchylenia standardowe cech $x$ i $y$],
  [$h_j$], [wyjście $j$-tego neuronu warstwy ukrytej],
  [$w_(j i), b_j$], [wagi i wyraz wolny neuronu warstwy ukrytej],
  [$v_j, c$], [wagi i wyraz wolny neuronu wyjściowego],
  [$p, p_k, p_(i k)$], [prawdopodobieństwo klasy (dla rekordu $i$ i klasy $k$)],
  [$T, p_(t k)$], [liczba drzew i prawdopodobieństwo klasy $k$ podane przez drzewo $t$],
  [$d$], [liczba cech],
  [$y_(i k)$], [1, gdy rekord $i$ należy do klasy $k$, w przeciwnym razie 0],
  [$"TP"_k, "FP"_k, "FN"_k$], [rekordy klasy $k$ rozpoznane poprawnie; rekordy innych klas
    rozpoznane jako $k$; rekordy klasy $k$ rozpoznane jako inna klasa],
  [$m_j$], [wartość metryki w $j$-tej części walidacji],
)
