#let accent = rgb("#7a4a2b")
#let dane = json("zbiory_danych/dry_bean/output/results.json")
#let drugi_zbior = json("zbiory_danych/breast_cancer_wisconsin/output/results.json")

#set page(margin: (x: 2.8cm, y: 2.5cm))
#set text(font: "Liberation Serif", size: 11pt, lang: "pl")
#set par(justify: true, leading: 0.75em)
#set heading(numbering: "1.")

#show heading: it => {
  set text(fill: accent)
  it
  v(0.3em)
}
#show figure.caption: it => text(style: "italic", size: 10pt)[#it]
#show raw.where(block: false): set text(font: "Liberation Mono", size: 9.5pt)
#show raw.where(block: true): set text(font: "Liberation Mono", size: 7pt)
#show raw.where(block: true): it => block(width: 100%, breakable: false, it)
#show table: set par(justify: false)
#show table: set text(size: 9.5pt)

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

#v(0.6em)
#align(center)[
  #text(size: 18pt, fill: accent)[*Analiza eksploracyjna zbioru danych Dry Bean*]
]
#v(0.3em)
#line(length: 100%, stroke: 0.5pt + accent)
#v(0.3em)

#let linie = (x, y) => if y == 0 { (bottom: 1pt + accent) } else { (bottom: 0.5pt + gray) }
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
#let rf_wszystkie = wszystkie_cechy(dane, "Random Forest")
#let mlp_wszystkie = wszystkie_cechy(dane, "MLP")

#let tabela_cech(model) = table(
  columns: 6,
  align: (left, center) + (right,) * 4,
  inset: 4pt,
  stroke: linie,
  [*metoda selekcji*], [*liczba cech*], [*accuracy*], [*recall*], [*F1*], [*czas [s]*],
  ..for wiersz in dane.porownanie_liczby_cech.filter(wiersz => wiersz.model == model) {
    (
      [#wiersz.metoda_selekcji], [#wiersz.liczba_cech], wynik(wiersz.accuracy),
      wynik(wiersz.recall), wynik(wiersz.f1), wynik(wiersz.czas_uczenia_s),
    )
  },
)

#let tabela_parametrow(model) = table(
  columns: 5,
  align: (left, left, right, right, right),
  inset: 4pt,
  stroke: linie,
  [*parametr*], [*wartość*], [*accuracy*], [*F1*], [*czas [s]*],
  ..for wiersz in dane.porownanie_parametrow.filter(wiersz => wiersz.model == model) {
    (
      [#wiersz.parametr], [#wiersz.wartosc], wynik(wiersz.accuracy), wynik(wiersz.f1),
      wynik(wiersz.czas_uczenia_s),
    )
  },
)

= Wprowadzenie

Sprawozdanie przedstawia moduł przetwarzania danych i moduł uczenia dla zbioru *Dry Bean*. Dwa
klasyfikatory -- las losowy (Random Forest, `RandomForestClassifier`) i sieć neuronowa MLP
(`MLPClassifier`) -- uczą się rozpoznawać odmianę ziarna fasoli (#dane.klasy.len() klas) na
podstawie #dane.liczba_cech cech liczbowych. Sprawozdanie porównuje uczenie na wszystkich cechach
z uczeniem na cechach wybranych (selekcja cech), opisuje krzywe błędu uczenia, metryki, czas
uczenia oraz wpływ wybranych parametrów obu modeli.

Testowanie na zbiorze testowym nie należy do tego etapu: zbiór testowy jest odłożony i program go
nie używa.

= Dane

Zbiór zawiera #(int(dane.liczba_rekordow) + int(dane.usuniete_duplikaty)) wierszy. Program usuwa
#dane.usuniete_duplikaty powtórzonych wierszy (identycznych we wszystkich kolumnach), aby ten sam
rekord nie trafił jednocześnie do danych uczących i walidujących. Liczba rekordów po usunięciu
duplikatów wynosi #dane.liczba_rekordow. Każdy rekord ma #dane.liczba_cech cech liczbowych i jedną
z klas (kolumna `Class`): #dane.klasy.join(", "). Liczba rekordów do nauki wynosi
#dane.liczba_rekordow_uczacych, a odłożonych do testu -- #dane.liczba_rekordow_testowych. Znaczenie cech i ich statystyki opisowe
przedstawiono w sprawozdaniu z analizy statystycznej.

= Program

Program napisano w języku Python z użyciem bibliotek scikit-learn (podział danych, standaryzacja,
selekcja cech, modele, metryki), pandas i numpy (dane) oraz matplotlib (wykresy). Wszystkie
parametry znajdują się w pliku `ustawienia.toml`, a program uruchamia polecenie
`task eksploracyjna`. Wyniki są zapisywane w katalogu `zbiory_danych/dry_bean/output/`: wykresy PNG
oraz plik `results.json`, z którego pochodzą wszystkie liczby w tym sprawozdaniu.

#figure(
  table(
    columns: (auto, 1fr),
    stroke: linie,
    [*Plik*], [*Zadanie*],
    [`src/przetwarzanie_danych.py`], [moduł przetwarzania danych: wczytanie, usunięcie duplikatów,
      kodowanie klas, podział danych, standaryzacja, selekcja cech],
    [`src/uczenie_modeli.py`], [moduł uczenia: pętle uczenia Random Forest i MLP, metryki, pomiar
      czasu uczenia],
    [`src/wykresy_uczenia.py`], [wykresy krzywych uczenia i porównań],
    [`src/analiza_eksploracyjna.py`], [uruchamia wszystkie warianty uczenia i zapisuje wyniki],
    [`src/ustawienia.py`], [wczytuje parametry z pliku `ustawienia.toml` i sprawdza ich poprawność],
  ),
  caption: [Pliki programu.],
)

= Przetwarzanie danych

== Kolejne kroki

Po wczytaniu danych i usunięciu powtórzonych wierszy `LabelEncoder` zamienia nazwy klas na liczby:
#dane.klasy.enumerate().map(((numer, klasa)) => [#klasa → #numer]).join(", "). Random Forest
korzysta z tych numerów bezpośrednio. Sieć MLP ma #dane.klasy.len() neuronów wyjściowych (po
jednym na klasę) z funkcją softmax; scikit-learn wewnętrznie zamienia numer klasy na wektor
binarny (kodowanie one-hot), w którym jedynka stoi na pozycji właściwej klasy.

Następnie `train_test_split` odkłada #dane.liczba_rekordow_testowych rekordów (część
#dane.ustawienia.czesc_testowa danych) jako zbiór testowy, zachowując proporcje klas
(`stratify`). Pozostałe rekordy (#dane.liczba_rekordow_uczacych) `StratifiedKFold` dzieli na
#liczba_czesci części po ok. #wielkosc_czesci rekordów, również z zachowaniem proporcji klas.
Każdy wariant modelu jest uczony #liczba_czesci razy: za każdym razem inna część jest danymi
walidującymi, a pozostałe są danymi uczącymi.

W każdej z tych #liczba_czesci prób dane są standaryzowane metodą z-score (`StandardScaler`):
średnia i odchylenie standardowe każdej cechy są liczone tylko z danych uczących, a dane walidujące
są przekształcane tymi samymi wartościami. Po standaryzacji cechy mają średnią 0 i odchylenie 1,
więc cechy o dużych wartościach (np. `Area`) nie dominują nad cechami o małych wartościach (np.
`ShapeFactor1`). Selekcja cech również korzysta tylko z danych uczących danej części.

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

Funkcja `prepare_fold` przygotowuje jedną część walidacji. `fit_transform` liczy średnią
i odchylenie z danych uczących i od razu je przekształca, a `transform` stosuje te same wartości do
danych walidujących. Selekcja cech dostaje tylko dane uczące, a wybrane kolumny są potem brane
z obu zbiorów.

== Selekcja cech

Program porównuje trzy warianty. Pierwszy to *wszystkie cechy* (#dane.liczba_cech). W wariancie
*ANOVA* dla każdej cechy osobno liczony jest test ANOVA F (`f_classif`). Duże F oznacza, że średnie
wartości cechy w poszczególnych klasach bardzo się różnią w porównaniu z rozrzutem wewnątrz klas,
czyli cecha dobrze rozdziela odmiany fasoli. Program bierze $k$ cech o największym F. W wariancie
*ANOVA + filtr korelacji* program idzie po rankingu ANOVA od najlepszej cechy i pomija cechę,
której korelacja Pearsona (wartość bezwzględna) z którąkolwiek cechą już wybraną wynosi co
najmniej #dane.ustawienia.prog_korelacji. Następnie bierze $k$ pierwszych pozostałych cech.

ANOVA ocenia każdą cechę osobno, więc może wybrać kilka cech niosących prawie tę samą informację.
Filtr korelacji zostawia z takiej grupy tylko cechę najwyżej w rankingu. Sprawdzane liczby cech
to $k$ = #liczby_cech.join(", "). Po filtrze korelacji zostaje tylko
#dane.cechy_po_filtrze_korelacji.len() cech, dlatego największa sprawdzana liczba cech wynosi
#dane.cechy_po_filtrze_korelacji.len() -- program zgłasza błąd, gdy metoda zostawia mniej cech, niż
podano w ustawieniach.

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
  text(size: 9.5pt)[
    #table(
      columns: 4,
      align: (right, left, right, center),
      inset: 4pt,
      stroke: linie,
      [*nr*], [*cecha*], [*F*], [*po filtrze*],
      ..for (numer, pozycja) in dane.ranking_cech_anova.enumerate(start: 1) {
        (
          [#numer], [#pozycja.cecha], [#pozycja.f],
          if pozycja.cecha in dane.cechy_po_filtrze_korelacji [tak] else [--],
        )
      },
    )
  ],
  caption: [Ranking cech testem ANOVA F na wszystkich danych do nauki (liczba rekordów:
    #dane.liczba_rekordow_uczacych). "tak" -- cecha zostaje po filtrze korelacji. W walidacji krzyżowej ranking i filtr są
    liczone osobno w każdej części, na jej danych uczących.],
)

#[
  #set par(justify: false)
  Filtr usuwa #usuniete_cechy.len() cech: #usuniete_cechy.map(raw).join(", "). Pięć cech zajmujących
  w rankingu miejsca od 2 do 6 (`ConvexArea`, `EquivDiameter`, `Perimeter`, `MinorAxisLength`,
  `MajorAxisLength`) zostało usuniętych, gdy jedyną wybraną cechą była `Area` -- każda z nich ma więc
  korelację co najmniej #dane.ustawienia.prog_korelacji z `Area`. Wszystkie te cechy opisują wielkość
  ziarna. Dlatego trzy najlepsze cechy według samej ANOVA to trzy miary wielkości (`Area`,
  `ConvexArea`, `EquivDiameter`), a trzy cechy po filtrze to `Area`, `ShapeFactor2`
  i `ShapeFactor1`.
]

= Uczenie modeli

== Random Forest

Las składa się z #las.liczba_drzew drzew decyzyjnych. Każde drzewo uczy się na losowej próbie
rekordów (losowanie ze zwracaniem -- bootstrap), a przy każdym podziale sprawdza tylko kilka
losowo wybranych cech: #las.liczba_cech_przy_podziale, czyli $floor(sqrt(16)) = 4$. Maksymalna
głębokość drzew to `bez_limitu`: drzewo dzieli dane, dopóki w liściach nie zostaną rekordy jednej
klasy. Prawdopodobieństwo klasy podawane przez las to średnia prawdopodobieństw ze wszystkich
drzew, a las wybiera klasę o największym prawdopodobieństwie.

Random Forest nie ma epok ani współczynnika uczenia. Dlatego program buduje las stopniowo
(`warm_start=True`): w każdym kroku dodaje #las.krok_drzew nowych drzew, a wcześniejsze zostają.
Po każdym kroku liczy błąd (log-loss) i trafność (accuracy) na danych uczących i walidujących,
więc na osi X krzywej uczenia jest liczba drzew zamiast epok.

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

Parametr `record_curve` decyduje, czy liczyć punkty krzywej uczenia. Program liczy je tylko
w wariantach, dla których rysuje krzywe (wszystkie cechy i porównanie parametrów); w porównaniu
liczby cech potrzebny jest tylko wynik końcowy.

== MLP

Sieć ma jedną warstwę ukrytą z #mlp.liczba_neuronow neuronami. Pozostałe ustawienia są domyślne
w scikit-learn: funkcja aktywacji ReLU, algorytm uczenia Adam, paczki po 200 rekordów. Jedno
wywołanie `partial_fit` to jedna epoka: sieć raz przechodzi przez wszystkie dane uczące i poprawia
wagi po każdej paczce. Po każdej epoce program liczy błąd i trafność na danych uczących
i walidujących, a uczenie kończy się po osiągnięciu maksymalnej liczby epok (#mlp.liczba_epok).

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

== Parametry

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: (left, right, left),
    stroke: linie,
    [*Parametr w `ustawienia.toml`*], [*Wartość*], [*Znaczenie*],
    [`seed`], [#dane.ustawienia.seed], [ziarno wszystkich losowych operacji],
    [`czesc_testowa`], [#dane.ustawienia.czesc_testowa], [część danych odłożona do testu],
    [`liczba_czesci_walidacji`], [#dane.ustawienia.liczba_czesci_walidacji], [liczba części
      w walidacji krzyżowej],
    [`prog_korelacji`], [#dane.ustawienia.prog_korelacji], [próg $|r|$ w filtrze korelacji],
    [`random_forest.liczba_drzew`], [#las.liczba_drzew], [liczba drzew w lesie],
    [`random_forest.krok_drzew`], [#las.krok_drzew], [liczba drzew dodawana w jednym kroku],
    [`random_forest.maksymalna_glebokosc`], [#las.maksymalna_glebokosc], [maksymalna głębokość
      drzewa],
    [`random_forest.liczba_cech_przy_podziale`], [#las.liczba_cech_przy_podziale], [liczba
      losowych cech sprawdzanych przy podziale],
    [`mlp.liczba_neuronow`], [#mlp.liczba_neuronow], [liczba neuronów w warstwie ukrytej],
    [`mlp.wspolczynnik_uczenia`], [#mlp.wspolczynnik_uczenia], [wielkość kroku, o jaki algorytm
      Adam zmienia wagi],
    [`mlp.liczba_epok`], [#mlp.liczba_epok], [maksymalna liczba epok],
  ),
  caption: [Parametry użyte w sprawozdaniu. Wartości dla Random Forest i MLP są takie same jak
    wartości domyślne w scikit-learn; krok drzew to parametr programu, potrzebny do krzywej uczenia
    lasu.],
) <parametry>

== Metryki i czas uczenia

Po zakończeniu uczenia w danej części model przewiduje klasy danych walidujących, a program liczy
cztery metryki: accuracy, precision, recall i F1. Precision, recall i F1 są liczone osobno dla
każdej klasy i uśredniane (macro), więc każda odmiana fasoli liczy się tak samo, niezależnie od
liczby jej rekordów. Wynik wariantu to średnia ± odchylenie standardowe z #liczba_czesci części.
Krzywe uczenia pokazują log-loss i accuracy uśrednione z #liczba_czesci części.

Czas uczenia mierzy `time.perf_counter()` -- tylko wywołania `fit` i `partial_fit`, bez liczenia
punktów krzywej. Czas jednej części to suma tych pomiarów, a w tabelach podano średnią
z #liczba_czesci części. Polecenie `task eksploracyjna` ustawia obliczenia na jednym wątku
procesora (`OMP_NUM_THREADS=1`); Random Forest w scikit-learn domyślnie też używa jednego wątku,
więc oba modele są mierzone w tych samych warunkach. Wzory metryk zebrano w rozdziale "Wzory".

= Wyniki

== Krzywe uczenia (wszystkie cechy, parametry domyślne)

Wykresy w tym podrozdziale dotyczą uczenia na wszystkich cechach z parametrami podanymi w @parametry[tabeli].

#figure(
  image("zbiory_danych/dry_bean/output/fig_krzywa_uczenia_rf.png", width: 100%),
  caption: [Random Forest: błąd (log-loss) i trafność na danych uczących i walidujących dla
    rosnącej liczby drzew.],
)

Na danych uczących las ma trafność prawie 1 i błąd bliski 0 już przy 10 drzewach: drzewa bez
limitu głębokości dzielą dane, aż zapamiętają rekordy uczące. Błąd nie spada do 0, bo każde drzewo
uczyło się na losowej próbie i części rekordów nie widziało. Dlatego las ocenia się na danych
walidujących. Tam błąd maleje przez cały wykres (z ok. 0,70 przy 10 drzewach do ok. 0,33 przy 100),
natomiast trafność rośnie tylko nieznacznie (z ok. 0,918 do ok. 0,923). Kolejne drzewa prawie nie
zmieniają wybieranej klasy, ale uśrednianie większej liczby drzew daje mniej skrajne
prawdopodobieństwa, więc las rzadziej jest bardzo pewny błędnej odpowiedzi -- a log-loss mocno
karze takie odpowiedzi. Wynik końcowy: accuracy #wynik(rf_wszystkie.accuracy), F1
#wynik(rf_wszystkie.f1).

#figure(
  image("zbiory_danych/dry_bean/output/fig_krzywa_uczenia_mlp.png", width: 100%),
  caption: [MLP: błąd (log-loss) i trafność na danych uczących i walidujących w kolejnych epokach.],
)

Błąd sieci MLP spada bardzo szybko w pierwszych ok. 10 epokach, a potem już powoli. Na danych
walidujących ustala się na ok. 0,18, a na danych uczących dalej powoli maleje (do ok. 0,15) -- sieć
coraz lepiej zna rekordy, na których się uczy. Różnica jest mała, a błąd walidacyjny do końca nie
rośnie, więc w ciągu #mlp.liczba_epok epok nie widać przeuczenia. Trafność walidacyjna ustala się
na ok. 0,93. Wynik końcowy: accuracy #wynik(mlp_wszystkie.accuracy), F1 #wynik(mlp_wszystkie.f1).

U obu modeli accuracy jest niższa niż recall i F1 uśrednione macro (np. MLP: accuracy
#mlp_wszystkie.accuracy.srednia, recall #mlp_wszystkie.recall.srednia). Accuracy to średnia recall
poszczególnych klas ważona liczbą ich rekordów, a uśrednianie macro traktuje wszystkie klasy
jednakowo (wzory w rozdziale "Wzory"). Wynika z tego, że słabiej rozpoznawane są klasy liczniejsze.

== Wszystkie cechy a wybrane cechy

#figure(
  image("zbiory_danych/dry_bean/output/fig_porownanie_liczby_cech.png", width: 100%),
  caption: [F1 na danych walidujących dla różnej liczby wybranych cech. Punkty -- średnia
    z #liczba_czesci części, pionowe kreski -- odchylenie standardowe, linie przerywane -- wynik na
    wszystkich cechach.],
)

Na tym zbiorze filtr korelacji wyraźnie pomaga. Przy 3 cechach sama ANOVA wybiera trzy miary
wielkości ziarna i osiąga tylko F1 #cechy("Random Forest", "ANOVA", "3").f1.srednia (Random Forest)
i #cechy("MLP", "ANOVA", "3").f1.srednia (MLP). Trzy cechy wybrane z filtrem (`Area`,
`ShapeFactor2`, `ShapeFactor1`) dają F1 #cechy("Random Forest", "ANOVA + filtr korelacji", "3").f1.srednia
i #cechy("MLP", "ANOVA + filtr korelacji", "3").f1.srednia. Czwarta cecha z filtrem
(`AspectRation`) prawie nic nie zmienia, a przy 6 i 8 cechach wariant z filtrem nadal wyprzedza
samą ANOVA.

Przy 8 cechach z filtrem wynik jest taki sam jak na wszystkich #dane.liczba_cech cechach albo
lepszy: Random Forest #wynik(cechy("Random Forest", "ANOVA + filtr korelacji", "8").f1) wobec
#wynik(rf_wszystkie.f1), MLP #wynik(cechy("MLP", "ANOVA + filtr korelacji", "8").f1) wobec
#wynik(mlp_wszystkie.f1). Połowa cech wystarcza więc do uzyskania pełnego wyniku. Odchylenia
standardowe są małe (pionowe kreski prawie niewidoczne), bo każda część walidująca ma ok.
#wielkosc_czesci rekordów -- różnice między wariantami są więc wiarygodne.

Selekcja skraca czas uczenia lasu: z #rf_wszystkie.czas_uczenia_s.srednia s dla
#dane.liczba_cech cech do #cechy("Random Forest", "ANOVA + filtr korelacji", "8").czas_uczenia_s.srednia s
dla 8 cech z filtrem i #cechy("Random Forest", "ANOVA + filtr korelacji", "3").czas_uczenia_s.srednia s
dla 3 cech. Przy każdym podziale drzewo sprawdza $floor(sqrt(k))$ losowych cech: 4 cechy dla
16 cech, 2 dla 4--8 cech i 1 dla 3 cech -- czasy układają się według tej samej kolejności. Czas MLP
zmienia się niewiele (z #mlp_wszystkie.czas_uczenia_s.srednia s do
#cechy("MLP", "ANOVA + filtr korelacji", "8").czas_uczenia_s.srednia s).

#figure(
  text(size: 9pt, tabela_cech("Random Forest")),
  caption: [Random Forest -- wyniki dla różnych metod selekcji i liczby cech (średnia ± odchylenie
    z #liczba_czesci części).],
)

#figure(
  text(size: 9pt, tabela_cech("MLP")),
  caption: [MLP -- wyniki dla różnych metod selekcji i liczby cech (średnia ± odchylenie
    z #liczba_czesci części).],
)

== Wpływ parametrów

Na każdym wykresie zmienia się jeden parametr, a pozostałe mają wartości podane w @parametry[tabeli]. Modele uczą
się na wszystkich cechach. Wykresy pokazują błąd i trafność na danych walidujących (średnia
z #liczba_czesci części).

#figure(
  image("zbiory_danych/dry_bean/output/fig_porownanie_rf_glebokosc.png", width: 100%),
  caption: [Random Forest -- porównanie maksymalnej głębokości drzewa.],
)

Głębokość 3 jest za mała: drzewo o głębokości 3 ma najwyżej $2^3 = 8$ liści, czyli niewiele więcej
niż klas (#dane.klasy.len()), więc nie może dokładnie oddzielić od siebie podobnych odmian.
Trafność wynosi tylko
#wynik(parametr("Random Forest", "maksymalna głębokość", "3").accuracy), a F1 jeszcze mniej:
#wynik(parametr("Random Forest", "maksymalna głębokość", "3").f1). Tak duża różnica oznacza, że
część klas jest rozpoznawana bardzo słabo, bo F1 macro liczy każdą klasę jednakowo. Głębokość 6
daje F1 #parametr("Random Forest", "maksymalna głębokość", "6").f1.srednia, a drzewa bez limitu --
najlepszy wynik #parametr("Random Forest", "maksymalna głębokość", "bez_limitu").f1.srednia.

Głębokość 6 ma jednak najmniejszy błąd log-loss (ok. 0,27), mimo niższej trafności niż drzewa bez
limitu. Log-loss ocenia także pewność odpowiedzi: płytsze drzewa kończą się liśćmi z rekordami
różnych klas, więc podają ostrożniejsze prawdopodobieństwa. Drzewa bez limitu mają liście z jedną
klasą, więc każde drzewo jest całkowicie pewne swojej odpowiedzi -- również błędnej. Dlatego ich
błąd jest wysoki przy 10 drzewach i maleje, gdy uśrednia się więcej drzew. Czas uczenia rośnie
z głębokością: #parametr("Random Forest", "maksymalna głębokość", "3").czas_uczenia_s.srednia s,
#parametr("Random Forest", "maksymalna głębokość", "6").czas_uczenia_s.srednia s i
#parametr("Random Forest", "maksymalna głębokość", "bez_limitu").czas_uczenia_s.srednia s.

#figure(
  image("zbiory_danych/dry_bean/output/fig_porownanie_rf_cechy_przy_podziale.png", width: 100%),
  caption: [Random Forest -- porównanie liczby losowych cech sprawdzanych przy podziale.],
)

Liczba cech sprawdzanych przy podziale prawie nie zmienia wyniku: F1 wynosi
#parametr("Random Forest", "cechy przy podziale", "1").f1.srednia (1 cecha),
#parametr("Random Forest", "cechy przy podziale", "pierwiastek (4)").f1.srednia (pierwiastek,
4 cechy) i #parametr("Random Forest", "cechy przy podziale", "wszystkie (16)").f1.srednia (wszystkie
16 cech). Trafność różni się o mniej niż 0,01 (oś Y wykresu obejmuje zakres tylko ok. 0,01), a błąd
log-loss jest najmniejszy dla 1 cechy. Bardzo różny jest natomiast czas uczenia:
#parametr("Random Forest", "cechy przy podziale", "1").czas_uczenia_s.srednia s,
#parametr("Random Forest", "cechy przy podziale", "pierwiastek (4)").czas_uczenia_s.srednia s i
#parametr("Random Forest", "cechy przy podziale", "wszystkie (16)").czas_uczenia_s.srednia s --
im więcej cech drzewo sprawdza przy każdym podziale, tym dłużej się uczy.

#figure(
  image("zbiory_danych/dry_bean/output/fig_porownanie_mlp_wspolczynnik_uczenia.png", width: 100%),
  caption: [MLP -- porównanie współczynnika uczenia.],
)

Przy współczynniku uczenia 0,0001 krok jest mały: błąd spada powoli i zbliża się do pozostałych
krzywych dopiero po ok. 100 epokach (F1
#parametr("MLP", "współczynnik uczenia", "0,0001").f1.srednia). Wartość 0,001 daje gładki spadek
błędu i najlepszy wynik (F1 #parametr("MLP", "współczynnik uczenia", "0,001").f1.srednia). Przy
0,01 błąd jest najniższy już w pierwszych epokach, a potem powoli rośnie (do ok. 0,25), a krzywa
jest poszarpana -- duże kroki zmieniają wagi zbyt gwałtownie. Rosnący błąd walidacyjny to objaw
przeuczenia: sieć coraz mocniej dopasowuje się do danych uczących (F1
#parametr("MLP", "współczynnik uczenia", "0,01").f1.srednia).

#figure(
  image("zbiory_danych/dry_bean/output/fig_porownanie_mlp_liczba_neuronow.png", width: 100%),
  caption: [MLP -- porównanie liczby neuronów w warstwie ukrytej.],
)

Sieć z 10 neuronami uczy się najwolniej i kończy z nieco niższym wynikiem (F1
#parametr("MLP", "liczba neuronów", "10").f1.srednia). Sieci ze 100 i 300 neuronami uczą się
szybko i osiągają ten sam wynik (F1 #parametr("MLP", "liczba neuronów", "100").f1.srednia
i #parametr("MLP", "liczba neuronów", "300").f1.srednia). Więcej neuronów to więcej wag do
policzenia, więc czas uczenia rośnie:
#parametr("MLP", "liczba neuronów", "10").czas_uczenia_s.srednia s,
#parametr("MLP", "liczba neuronów", "100").czas_uczenia_s.srednia s i
#parametr("MLP", "liczba neuronów", "300").czas_uczenia_s.srednia s -- 300 neuronów wydłuża uczenie
prawie dwukrotnie bez poprawy wyniku.

#figure(
  text(size: 9pt, tabela_parametrow("Random Forest")),
  caption: [Random Forest -- wyniki dla różnych wartości parametrów (średnia ± odchylenie
    z #liczba_czesci części).],
)

#figure(
  text(size: 9pt, tabela_parametrow("MLP")),
  caption: [MLP -- wyniki dla różnych wartości parametrów (średnia ± odchylenie z #liczba_czesci
    części).],
)

== Czas uczenia

Na wszystkich cechach uczenie jednej części trwa #rf_wszystkie.czas_uczenia_s.srednia s dla
Random Forest i #mlp_wszystkie.czas_uczenia_s.srednia s dla MLP -- las uczy się ok. 2 razy
szybciej. Czas lasu zależy przede wszystkim od liczby cech sprawdzanych przy podziale i od
głębokości drzew, a czas MLP -- od liczby neuronów. Selekcja cech skraca uczenie lasu prawie
o połowę, a uczenia MLP tylko nieznacznie. Czasy zależą od komputera, na którym uruchomiono
program; porównywać można proporcje między wariantami.

== Random Forest i MLP na obu zbiorach danych

#figure(
  table(
    columns: (1fr, auto, auto, auto, auto, auto),
    align: (left, left, right, right, right, right),
    inset: 4pt,
    stroke: linie,
    [*Zbiór*], [*Model*], [*Rekordy \ do nauki*], [*Accuracy*], [*F1*], [*Czas [s]*],
    ..for zbior in (dane, drugi_zbior) {
      for model in ("Random Forest", "MLP") {
        let wiersz = wszystkie_cechy(zbior, model)
        (
          [#zbior.nazwa_zbioru], [#model], [#zbior.liczba_rekordow_uczacych],
          wynik(wiersz.accuracy), wynik(wiersz.f1), wynik(wiersz.czas_uczenia_s),
        )
      }
    },
  ),
  caption: [Oba modele na obu zbiorach (wszystkie cechy, średnia ± odchylenie z #liczba_czesci
    części). Wyniki zbioru Breast Cancer Wisconsin pochodzą z tego samego programu.],
)

Na zbiorze Dry Bean MLP ma wyższy F1 niż Random Forest, a różnica jest większa niż odchylenia
standardowe, więc przewaga MLP jest wyraźna. Na zbiorze Breast Cancer MLP także ma nieco wyższy F1,
ale różnica jest mniejsza niż odchylenia -- tam oba modele działają porównywalnie. Random Forest
uczy się szybciej na obu zbiorach. Na zbiorze Dry Bean uczenie trwa dłużej, bo ma on dużo więcej
rekordów.

= Wzory

#let cov = math.op("cov")

#block(breakable: false, width: 100%)[
  *Standaryzacja (z-score)* -- $mu$ i $sigma$ liczone z danych uczących danej części:
  $ z = (x - mu) / sigma, quad mu = 1/n sum_(i=1)^n x_i, quad sigma = sqrt(1/n sum_(i=1)^n (x_i - mu)^2) $
]

#block(breakable: false, width: 100%)[
  *Test ANOVA F* -- licznik to rozrzut średnich klas, mianownik to rozrzut wewnątrz klas:
  $ F = (1/(K-1) sum_(k=1)^K n_k (overline(x)_k - overline(x))^2) / (1/(n-K) sum_(k=1)^K sum_(i in k) (x_i - overline(x)_k)^2) $
]

#block(breakable: false, width: 100%)[
  *Korelacja Pearsona (filtr korelacji)* -- cecha jest pomijana, gdy $|r| >= "0,9"$ dla którejś
  cechy już wybranej:
  $ r = cov(x, y) / (s_x dot s_y) $
]

#block(breakable: false, width: 100%)[
  *Random Forest* -- prawdopodobieństwo klasy $k$ i liczba cech sprawdzanych przy podziale
  (u nas $floor(sqrt(16)) = 4$):
  $ p_k = 1/T sum_(t=1)^T p_(t k), quad "liczba cech przy podziale" = floor(sqrt(d)) $
]

#block(breakable: false, width: 100%)[
  *Neuron warstwy ukrytej (ReLU) i wyjście sieci (softmax)* -- $p_k$ to prawdopodobieństwo
  klasy $k$:
  $ h_j = max(0, sum_i w_(j i) z_i + b_j), quad p_k = e^(a_k) / (sum_(l=1)^K e^(a_l)),
    quad a_k = sum_j v_(k j) h_j + c_k $
]

#block(breakable: false, width: 100%)[
  *Błąd uczenia (log-loss, entropia krzyżowa):*
  $ L = -1/n sum_(i=1)^n sum_(k=1)^K y_(i k) ln p_(i k) $
]

#block(breakable: false, width: 100%)[
  *Precision, recall i F1 klasy $k$:*
  $ P_k = "TP"_k / ("TP"_k + "FP"_k), quad R_k = "TP"_k / ("TP"_k + "FN"_k), quad
    "F1"_k = (2 dot P_k dot R_k) / (P_k + R_k) $
]

#block(breakable: false, width: 100%)[
  *Uśrednianie macro:*
  $ P = 1/K sum_(k=1)^K P_k, quad R = 1/K sum_(k=1)^K R_k, quad "F1" = 1/K sum_(k=1)^K "F1"_k $
]

#block(breakable: false, width: 100%)[
  *Accuracy* -- odsetek poprawnie rozpoznanych rekordów, czyli recall klas ważony liczbą ich
  rekordów:
  $ "accuracy" = "liczba poprawnie rozpoznanych rekordów" / n = sum_(k=1)^K n_k / n R_k $
]

#block(breakable: false, width: 100%)[
  *Średnia i odchylenie standardowe z 5 części walidacji:*
  $ overline(m) = 1/5 sum_(j=1)^5 m_j, quad s = sqrt(1/4 sum_(j=1)^5 (m_j - overline(m))^2) $
]

*Przykład z naszych danych:* F1 lasu losowego na wszystkich cechach to #wynik(rf_wszystkie.f1) --
średnia F1 z 5 części wynosi #rf_wszystkie.f1.srednia, a odchylenie standardowe tych 5 wartości
#rf_wszystkie.f1.odchylenie.

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    stroke: linie,
    [*Symbol*], [*Znaczenie*],
    [$n$], [liczba rekordów (w danym zbiorze lub danej części)],
    [$x_i$], [wartość cechy dla $i$-tego rekordu],
    [$mu, sigma$], [średnia i odchylenie standardowe cechy na danych uczących],
    [$z$], [wartość cechy po standaryzacji],
    [$K$], [liczba klas (u nas #dane.klasy.len())],
    [$n_k$], [liczba rekordów klasy $k$],
    [$overline(x)_k, overline(x)$], [średnia cechy w klasie $k$ i średnia cechy we wszystkich
      rekordach],
    [$r$], [współczynnik korelacji Pearsona dwóch cech $x$ i $y$],
    [$cov(x, y), s_x, s_y$], [kowariancja oraz odchylenia standardowe cech $x$ i $y$],
    [$T, p_(t k)$], [liczba drzew i prawdopodobieństwo klasy $k$ podane przez drzewo $t$],
    [$d$], [liczba cech],
    [$h_j$], [wyjście $j$-tego neuronu warstwy ukrytej],
    [$w_(j i), b_j$], [wagi i wyraz wolny neuronu warstwy ukrytej],
    [$a_k, v_(k j), c_k$], [suma ważona, wagi i wyraz wolny $k$-tego neuronu wyjściowego],
    [$p_k, p_(i k)$], [prawdopodobieństwo klasy $k$ (dla rekordu $i$)],
    [$y_(i k)$], [1, gdy rekord $i$ należy do klasy $k$, w przeciwnym razie 0],
    [$"TP"_k, "FP"_k, "FN"_k$], [rekordy klasy $k$ rozpoznane poprawnie; rekordy innych klas
      rozpoznane jako $k$; rekordy klasy $k$ rozpoznane jako inna klasa],
    [$m_j$], [wartość metryki w $j$-tej części walidacji],
  ),
  caption: [Oznaczenia użyte we wzorach.],
)

= Wnioski

- Oba modele dobrze rozpoznają odmiany fasoli: F1 na danych walidujących wynosi
  #rf_wszystkie.f1.srednia (Random Forest) i #mlp_wszystkie.f1.srednia (MLP); MLP jest nieco
  lepszy, a Random Forest uczy się ok. 2 razy szybciej.
- Random Forest zapamiętuje dane uczące, dlatego liczy się jego wynik na danych walidujących.
  Spośród sprawdzanych parametrów lasu największy wpływ na wynik ma głębokość drzew -- przy
  głębokości 3 wynik wyraźnie spada.
  Liczba cech przy podziale prawie nie zmienia wyniku, ale mocno zmienia czas uczenia.
- MLP z domyślnymi ustawieniami uczy się stabilnie i bez przeuczenia w #mlp.liczba_epok epokach.
  Za duży współczynnik uczenia (0,01) prowadzi do przeuczenia, a za mały (0,0001) wydłuża uczenie.
- Sama ANOVA wybiera powtarzające się miary wielkości ziarna, przez co przy małej liczbie cech
  wynik mocno spada. Filtr korelacji usuwa te powtórzenia: 8 cech wybranych z filtrem daje wynik
  taki jak wszystkie #dane.liczba_cech cech albo lepszy, a uczenie lasu skraca się prawie o połowę.
