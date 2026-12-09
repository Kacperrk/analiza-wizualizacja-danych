import json
from dataclasses import replace
from pathlib import Path

from przetwarzanie_danych import (
    ANOVA_ONLY,
    ANOVA_WITH_CORRELATION_FILTER,
    NO_SELECTION,
    FeatureSelection,
    FoldIndices,
    PreparedDataset,
    compute_anova_f_scores,
    prepare_dataset,
    rank_feature_indices,
    remove_correlated_features,
    split_into_folds,
)
from uczenie_modeli import METRIC_NAMES, CrossValidationResult, LearningCurve, cross_validate
from ustawienia import (
    DatasetConfig,
    MlpSettings,
    RandomForestSettings,
    Settings,
    describe_max_depth,
    describe_max_features,
    load_settings,
)
from wykresy_uczenia import (
    plot_feature_count_comparison,
    plot_learning_curve,
    plot_parameter_comparison,
)


def format_number(value: float, decimals: int = 3) -> str:
    return f"{value:.{decimals}f}".replace(".", ",")


def format_plain_number(value: float) -> str:
    return str(value).replace(".", ",")


def describe_model(model_settings: MlpSettings | RandomForestSettings) -> str:
    if isinstance(model_settings, MlpSettings):
        return "MLP"
    return "Random Forest"


def model_file_key(model_settings: MlpSettings | RandomForestSettings) -> str:
    if isinstance(model_settings, MlpSettings):
        return "mlp"
    return "rf"


def curve_x_label(model_settings: MlpSettings | RandomForestSettings) -> str:
    if isinstance(model_settings, MlpSettings):
        return "epoka"
    return "liczba drzew"


def describe_metrics(result: CrossValidationResult) -> dict:
    description: dict = {}
    for metric_name in METRIC_NAMES:
        description[metric_name] = {
            "srednia": format_number(result.metric_means[metric_name]),
            "odchylenie": format_number(result.metric_deviations[metric_name]),
        }
    description["czas_uczenia_s"] = {
        "srednia": format_number(result.training_seconds_mean, 2),
        "odchylenie": format_number(result.training_seconds_deviation, 2),
    }
    return description


def describe_feature_count_row(
    model_name: str, method: str, feature_count: int, result: CrossValidationResult
) -> dict:
    row: dict = {
        "model": model_name,
        "metoda_selekcji": method,
        "liczba_cech": str(feature_count),
    }
    return row | describe_metrics(result)


def describe_parameter_row(
    model_name: str, parameter_name: str, value_label: str, result: CrossValidationResult
) -> dict:
    row: dict = {
        "model": model_name,
        "parametr": parameter_name,
        "wartosc": value_label,
    }
    return row | describe_metrics(result)


def run_experiment(
    dataset: PreparedDataset,
    folds: list[FoldIndices],
    selection: FeatureSelection,
    model_settings: MlpSettings | RandomForestSettings,
    seed: int,
    description: str,
    record_curve: bool,
) -> CrossValidationResult:
    result = cross_validate(dataset, folds, selection, model_settings, seed, record_curve)
    print(
        f"  {description}: F1 = {format_number(result.metric_means['f1'])}, "
        f"czas uczenia = {format_number(result.training_seconds_mean, 2)} s"
    )
    return result


def run_feature_count_comparison(
    config: DatasetConfig,
    dataset: PreparedDataset,
    folds: list[FoldIndices],
    settings: Settings,
) -> list[dict]:
    total_feature_count = len(dataset.feature_names)
    rows: list[dict] = []
    selected_results: dict = {}
    baseline_results: dict[str, CrossValidationResult] = {}

    for model_settings in [settings.mlp, settings.random_forest]:
        model_name = describe_model(model_settings)
        baseline_selection = FeatureSelection(
            NO_SELECTION, total_feature_count, settings.correlation_threshold
        )
        baseline_result = run_experiment(
            dataset,
            folds,
            baseline_selection,
            model_settings,
            settings.seed,
            f"{model_name}, {NO_SELECTION} ({total_feature_count})",
            record_curve=True,
        )
        baseline_results[model_name] = baseline_result
        rows.append(
            describe_feature_count_row(
                model_name, NO_SELECTION, total_feature_count, baseline_result
            )
        )
        plot_learning_curve(
            baseline_result.average_curve,
            curve_x_label(model_settings),
            f"{config.display_name} – {model_name}, wszystkie cechy (średnia z części walidacji)",
            config.output_dir / f"fig_krzywa_uczenia_{model_file_key(model_settings)}.png",
        )

        for method in [ANOVA_ONLY, ANOVA_WITH_CORRELATION_FILTER]:
            method_results: list[CrossValidationResult] = []
            for feature_count in config.feature_counts:
                selection = FeatureSelection(method, feature_count, settings.correlation_threshold)
                result = run_experiment(
                    dataset,
                    folds,
                    selection,
                    model_settings,
                    settings.seed,
                    f"{model_name}, {method}, liczba cech = {feature_count}",
                    record_curve=False,
                )
                method_results.append(result)
                rows.append(describe_feature_count_row(model_name, method, feature_count, result))
            selected_results[(model_name, method)] = method_results

    plot_feature_count_comparison(
        config.feature_counts,
        selected_results,
        baseline_results,
        total_feature_count,
        f"{config.display_name} – porównanie metod selekcji cech",
        config.output_dir / "fig_porownanie_liczby_cech.png",
    )
    return rows


def compare_parameter(
    dataset: PreparedDataset,
    folds: list[FoldIndices],
    settings: Settings,
    parameter_name: str,
    model_variants: list[MlpSettings | RandomForestSettings],
    value_labels: list[str],
    title: str,
    output_path: Path,
) -> list[dict]:
    selection = FeatureSelection(
        NO_SELECTION, len(dataset.feature_names), settings.correlation_threshold
    )
    curves: list[LearningCurve] = []
    rows: list[dict] = []
    for model_settings, value_label in zip(model_variants, value_labels):
        model_name = describe_model(model_settings)
        result = run_experiment(
            dataset,
            folds,
            selection,
            model_settings,
            settings.seed,
            f"{model_name}, {parameter_name} = {value_label}",
            record_curve=True,
        )
        curves.append(result.average_curve)
        rows.append(describe_parameter_row(model_name, parameter_name, value_label, result))
    plot_parameter_comparison(
        curves, value_labels, parameter_name, curve_x_label(model_variants[0]), title, output_path
    )
    return rows


def run_parameter_comparison(
    config: DatasetConfig,
    dataset: PreparedDataset,
    folds: list[FoldIndices],
    settings: Settings,
) -> list[dict]:
    comparison = settings.parameter_comparison
    total_feature_count = len(dataset.feature_names)
    rows: list[dict] = []

    rows.extend(
        compare_parameter(
            dataset,
            folds,
            settings,
            "współczynnik uczenia",
            [
                replace(settings.mlp, learning_rate=value)
                for value in comparison.mlp_learning_rates
            ],
            [format_plain_number(value) for value in comparison.mlp_learning_rates],
            f"{config.display_name} – MLP, porównanie współczynnika uczenia",
            config.output_dir / "fig_porownanie_mlp_wspolczynnik_uczenia.png",
        )
    )
    rows.extend(
        compare_parameter(
            dataset,
            folds,
            settings,
            "liczba neuronów",
            [
                replace(settings.mlp, hidden_neurons=value)
                for value in comparison.mlp_hidden_neurons
            ],
            [str(value) for value in comparison.mlp_hidden_neurons],
            f"{config.display_name} – MLP, porównanie liczby neuronów",
            config.output_dir / "fig_porownanie_mlp_liczba_neuronow.png",
        )
    )
    rows.extend(
        compare_parameter(
            dataset,
            folds,
            settings,
            "maksymalna głębokość",
            [
                replace(settings.random_forest, max_depth=value)
                for value in comparison.forest_max_depths
            ],
            [describe_max_depth(value) for value in comparison.forest_max_depths],
            f"{config.display_name} – Random Forest, porównanie maksymalnej głębokości drzewa",
            config.output_dir / "fig_porownanie_rf_glebokosc.png",
        )
    )
    rows.extend(
        compare_parameter(
            dataset,
            folds,
            settings,
            "cechy przy podziale",
            [
                replace(settings.random_forest, max_features=value)
                for value in comparison.forest_max_features
            ],
            [
                describe_max_features(value, total_feature_count)
                for value in comparison.forest_max_features
            ],
            f"{config.display_name} – Random Forest, porównanie liczby cech przy podziale",
            config.output_dir / "fig_porownanie_rf_cechy_przy_podziale.png",
        )
    )
    return rows


def describe_settings(settings: Settings, total_feature_count: int) -> dict:
    return {
        "seed": str(settings.seed),
        "czesc_testowa": format_plain_number(settings.data_split.test_size),
        "liczba_czesci_walidacji": str(settings.data_split.fold_count),
        "prog_korelacji": format_plain_number(settings.correlation_threshold),
        "mlp": {
            "liczba_neuronow": str(settings.mlp.hidden_neurons),
            "wspolczynnik_uczenia": format_plain_number(settings.mlp.learning_rate),
            "liczba_epok": str(settings.mlp.epochs),
        },
        "random_forest": {
            "liczba_drzew": str(settings.random_forest.tree_count),
            "krok_drzew": str(settings.random_forest.tree_step),
            "maksymalna_glebokosc": describe_max_depth(settings.random_forest.max_depth),
            "liczba_cech_przy_podziale": describe_max_features(
                settings.random_forest.max_features, total_feature_count
            ),
        },
    }


def build_results(
    config: DatasetConfig,
    dataset: PreparedDataset,
    settings: Settings,
    feature_count_rows: list[dict],
    parameter_rows: list[dict],
) -> dict:
    f_scores = compute_anova_f_scores(dataset.train_features, dataset.train_labels)
    ranked_indices = rank_feature_indices(dataset.train_features, dataset.train_labels)
    uncorrelated_indices = remove_correlated_features(
        dataset.train_features, ranked_indices, settings.correlation_threshold
    )
    return {
        "nazwa_zbioru": config.display_name,
        "liczba_rekordow": str(dataset.record_count),
        "usuniete_duplikaty": str(dataset.removed_duplicate_count),
        "liczba_cech": str(len(dataset.feature_names)),
        "klasy": dataset.class_names,
        "liczba_rekordow_uczacych": str(len(dataset.train_labels)),
        "liczba_rekordow_testowych": str(len(dataset.test_labels)),
        "ustawienia": describe_settings(settings, len(dataset.feature_names)),
        "ranking_cech_anova": [
            {"cecha": dataset.feature_names[index], "f": format_number(float(f_scores[index]), 1)}
            for index in ranked_indices
        ],
        "cechy_po_filtrze_korelacji": [
            dataset.feature_names[index] for index in uncorrelated_indices
        ],
        "porownanie_liczby_cech": feature_count_rows,
        "porownanie_parametrow": parameter_rows,
    }


def save_results_json(results: dict, output_dir: Path) -> None:
    results_path = output_dir / "results.json"
    with results_path.open("w", encoding="utf-8") as results_file:
        json.dump(results, results_file, ensure_ascii=False, indent=2)


def run_dataset_analysis(config: DatasetConfig, settings: Settings) -> None:
    config.output_dir.mkdir(parents=True, exist_ok=True)
    dataset = prepare_dataset(config, settings.data_split, settings.seed)
    folds = split_into_folds(
        dataset.train_labels, settings.data_split.fold_count, settings.seed
    )
    print(
        f"{config.display_name}: {dataset.record_count} rekordów "
        f"(usunięte duplikaty: {dataset.removed_duplicate_count}), "
        f"do nauki {len(dataset.train_labels)}, odłożone do testu {len(dataset.test_labels)}"
    )

    print("Porównanie metod selekcji i liczby cech:")
    feature_count_rows = run_feature_count_comparison(config, dataset, folds, settings)
    print("Porównanie ustawień parametrów (wszystkie cechy):")
    parameter_rows = run_parameter_comparison(config, dataset, folds, settings)

    results = build_results(config, dataset, settings, feature_count_rows, parameter_rows)
    save_results_json(results, config.output_dir)
    print(f"{config.display_name}: zapisano wyniki w {config.output_dir}")


def main() -> None:
    settings = load_settings()
    for config in settings.datasets:
        run_dataset_analysis(config, settings)


if __name__ == "__main__":
    main()
