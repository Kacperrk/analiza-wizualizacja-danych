import math
import tomllib
from dataclasses import dataclass
from pathlib import Path

ANALYSIS_DIR: Path = Path(__file__).resolve().parent.parent
SETTINGS_PATH: Path = ANALYSIS_DIR / "ustawienia.toml"
DATASETS_DIR: Path = ANALYSIS_DIR / "zbiory_danych"

MAX_COMPARED_VALUES: int = 6

NO_LIMIT: str = "bez_limitu"
SQUARE_ROOT: str = "pierwiastek"
ALL_FEATURES: str = "wszystkie"

DATASET_DISPLAY_NAMES: dict[str, str] = {
    "breast_cancer_wisconsin": "Breast Cancer Wisconsin (Diagnostic)",
    "dry_bean": "Dry Bean",
}
DATASET_CLASS_COLUMNS: dict[str, str] = {
    "breast_cancer_wisconsin": "diagnosis",
    "dry_bean": "Class",
}


@dataclass(frozen=True)
class DatasetConfig:
    key: str
    display_name: str
    input_dir: Path
    output_dir: Path
    class_column: str
    feature_counts: list[int]


@dataclass(frozen=True)
class DataSplitSettings:
    test_size: float
    fold_count: int


@dataclass(frozen=True)
class MlpSettings:
    hidden_neurons: int
    learning_rate: float
    epochs: int


@dataclass(frozen=True)
class RandomForestSettings:
    tree_count: int
    tree_step: int
    max_depth: int | None
    max_features: int | str | None


@dataclass(frozen=True)
class ParameterComparisonSettings:
    mlp_learning_rates: list[float]
    mlp_hidden_neurons: list[int]
    forest_max_depths: list[int | None]
    forest_max_features: list[int | str | None]


@dataclass(frozen=True)
class Settings:
    seed: int
    datasets: list[DatasetConfig]
    data_split: DataSplitSettings
    correlation_threshold: float
    mlp: MlpSettings
    random_forest: RandomForestSettings
    parameter_comparison: ParameterComparisonSettings


def parse_max_depth(value: int | str) -> int | None:
    if value == NO_LIMIT:
        return None
    if isinstance(value, int):
        return value
    raise ValueError(f"Niepoprawna maksymalna głębokość: {value}. Podaj liczbę albo '{NO_LIMIT}'.")


def parse_max_features(value: int | str) -> int | str | None:
    if value == SQUARE_ROOT:
        return "sqrt"
    if value == ALL_FEATURES:
        return None
    if isinstance(value, int):
        return value
    raise ValueError(
        f"Niepoprawna liczba cech przy podziale: {value}. "
        f"Podaj liczbę, '{SQUARE_ROOT}' albo '{ALL_FEATURES}'."
    )


def describe_max_depth(value: int | None) -> str:
    if value is None:
        return NO_LIMIT
    return str(value)


def describe_max_features(value: int | str | None, total_feature_count: int) -> str:
    if value is None:
        return f"{ALL_FEATURES} ({total_feature_count})"
    if value == "sqrt":
        return f"{SQUARE_ROOT} ({max(1, int(math.sqrt(total_feature_count)))})"
    return str(value)


def build_dataset_config(key: str, feature_counts: list[int]) -> DatasetConfig:
    if key not in DATASET_DISPLAY_NAMES:
        raise ValueError(f"Nieznany zbiór danych: {key}")
    dataset_dir = DATASETS_DIR / key
    return DatasetConfig(
        key=key,
        display_name=DATASET_DISPLAY_NAMES[key],
        input_dir=dataset_dir / "input",
        output_dir=dataset_dir / "output",
        class_column=DATASET_CLASS_COLUMNS[key],
        feature_counts=feature_counts,
    )


def validate_settings(settings: Settings) -> None:
    forest = settings.random_forest
    if forest.tree_count % forest.tree_step != 0:
        raise ValueError(
            f"Liczba drzew ({forest.tree_count}) musi być wielokrotnością "
            f"kroku drzew ({forest.tree_step})."
        )

    comparison = settings.parameter_comparison
    compared_values: dict[str, list] = {
        "mlp_wspolczynnik_uczenia": comparison.mlp_learning_rates,
        "mlp_liczba_neuronow": comparison.mlp_hidden_neurons,
        "rf_maksymalna_glebokosc": comparison.forest_max_depths,
        "rf_liczba_cech_przy_podziale": comparison.forest_max_features,
    }
    for name, values in compared_values.items():
        if len(values) > MAX_COMPARED_VALUES:
            raise ValueError(
                f"Parametr '{name}' ma {len(values)} wartości, "
                f"a można porównać najwyżej {MAX_COMPARED_VALUES}."
            )


def load_settings(settings_path: Path = SETTINGS_PATH) -> Settings:
    with settings_path.open("rb") as settings_file:
        raw_settings: dict = tomllib.load(settings_file)

    general = raw_settings["ogolne"]
    data_split = raw_settings["podzial_danych"]
    feature_selection = raw_settings["selekcja_cech"]
    mlp = raw_settings["mlp"]
    random_forest = raw_settings["random_forest"]
    comparison = raw_settings["porownanie_parametrow"]

    datasets = [
        build_dataset_config(key, [int(count) for count in feature_selection["liczby_cech"][key]])
        for key in general["analizowane_zbiory"]
    ]
    settings = Settings(
        seed=int(general["seed"]),
        datasets=datasets,
        data_split=DataSplitSettings(
            test_size=float(data_split["czesc_testowa"]),
            fold_count=int(data_split["liczba_czesci_walidacji"]),
        ),
        correlation_threshold=float(feature_selection["prog_korelacji"]),
        mlp=MlpSettings(
            hidden_neurons=int(mlp["liczba_neuronow"]),
            learning_rate=float(mlp["wspolczynnik_uczenia"]),
            epochs=int(mlp["liczba_epok"]),
        ),
        random_forest=RandomForestSettings(
            tree_count=int(random_forest["liczba_drzew"]),
            tree_step=int(random_forest["krok_drzew"]),
            max_depth=parse_max_depth(random_forest["maksymalna_glebokosc"]),
            max_features=parse_max_features(random_forest["liczba_cech_przy_podziale"]),
        ),
        parameter_comparison=ParameterComparisonSettings(
            mlp_learning_rates=[float(value) for value in comparison["mlp_wspolczynnik_uczenia"]],
            mlp_hidden_neurons=[int(value) for value in comparison["mlp_liczba_neuronow"]],
            forest_max_depths=[
                parse_max_depth(value) for value in comparison["rf_maksymalna_glebokosc"]
            ],
            forest_max_features=[
                parse_max_features(value) for value in comparison["rf_liczba_cech_przy_podziale"]
            ],
        ),
    )
    validate_settings(settings)
    return settings
