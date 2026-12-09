from pathlib import Path

import matplotlib

matplotlib.use("Agg")

import matplotlib.pyplot as plt
from matplotlib.axes import Axes
from matplotlib.figure import Figure

from przetwarzanie_danych import ANOVA_WITH_CORRELATION_FILTER
from uczenie_modeli import CrossValidationResult, LearningCurve

FIGURE_DPI: int = 150
LINE_WIDTH: float = 1.8
SERIES_COLORS: list[str] = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17"]
MODEL_COLORS: dict[str, str] = {"MLP": "#257de0", "Random Forest": "#f47230"}
TRAIN_COLOR: str = "#257de0"
VALIDATION_COLOR: str = "#f47230"


def style_axis(axis: Axes, title: str, x_label: str, y_label: str) -> None:
    axis.set_title(title)
    axis.set_xlabel(x_label)
    axis.set_ylabel(y_label)
    axis.grid(alpha=0.3)
    axis.legend()


def save_figure(figure: Figure, title: str, output_path: Path) -> None:
    figure.suptitle(title)
    figure.tight_layout()
    figure.savefig(output_path, dpi=FIGURE_DPI)
    plt.close(figure)


def draw_train_and_validation(
    axis: Axes, steps: list[int], train_values: list[float], validation_values: list[float]
) -> None:
    axis.plot(steps, train_values, color=TRAIN_COLOR, linewidth=LINE_WIDTH, label="dane uczące")
    axis.plot(
        steps,
        validation_values,
        color=VALIDATION_COLOR,
        linewidth=LINE_WIDTH,
        label="dane walidujące",
    )


def plot_learning_curve(curve: LearningCurve, x_label: str, title: str, output_path: Path) -> None:
    figure, (loss_axis, accuracy_axis) = plt.subplots(1, 2, figsize=(12, 4.5))
    draw_train_and_validation(loss_axis, curve.steps, curve.train_loss, curve.validation_loss)
    style_axis(loss_axis, "Błąd uczenia", x_label, "entropia krzyżowa (log-loss)")
    draw_train_and_validation(
        accuracy_axis, curve.steps, curve.train_accuracy, curve.validation_accuracy
    )
    style_axis(accuracy_axis, "Trafność", x_label, "accuracy")
    save_figure(figure, title, output_path)


def plot_parameter_comparison(
    curves: list[LearningCurve],
    value_labels: list[str],
    parameter_name: str,
    x_label: str,
    title: str,
    output_path: Path,
) -> None:
    figure, (loss_axis, accuracy_axis) = plt.subplots(1, 2, figsize=(12, 4.5))
    for curve, value_label, color in zip(curves, value_labels, SERIES_COLORS):
        label = f"{parameter_name} = {value_label}"
        loss_axis.plot(
            curve.steps, curve.validation_loss, color=color, linewidth=LINE_WIDTH, label=label
        )
        accuracy_axis.plot(
            curve.steps, curve.validation_accuracy, color=color, linewidth=LINE_WIDTH, label=label
        )
    style_axis(
        loss_axis, "Błąd na danych walidujących", x_label, "entropia krzyżowa (log-loss)"
    )
    style_axis(accuracy_axis, "Trafność na danych walidujących", x_label, "accuracy")
    save_figure(figure, title, output_path)


def plot_feature_count_comparison(
    feature_counts: list[int],
    selected_results: dict,
    baseline_results: dict[str, CrossValidationResult],
    total_feature_count: int,
    title: str,
    output_path: Path,
) -> None:
    figure, axis = plt.subplots(figsize=(11, 6.5))
    for (model_name, method), results in selected_results.items():
        means = [result.metric_means["f1"] for result in results]
        deviations = [result.metric_deviations["f1"] for result in results]
        line_style = "-" if method == ANOVA_WITH_CORRELATION_FILTER else ":"
        marker = "o" if method == ANOVA_WITH_CORRELATION_FILTER else "s"
        axis.errorbar(
            feature_counts,
            means,
            yerr=deviations,
            color=MODEL_COLORS[model_name],
            linestyle=line_style,
            linewidth=LINE_WIDTH,
            marker=marker,
            markersize=7,
            capsize=4,
            label=f"{model_name}, {method}",
        )
    for model_name, result in baseline_results.items():
        axis.axhline(
            result.metric_means["f1"],
            color=MODEL_COLORS[model_name],
            linestyle="--",
            linewidth=1.0,
            label=f"{model_name}, wszystkie cechy ({total_feature_count})",
        )
    axis.set_xticks(feature_counts)
    style_axis(
        axis,
        "Wynik F1 na danych walidujących (średnia ± odchylenie z części walidacji)",
        "liczba wybranych cech",
        "F1 (macro)",
    )
    axis.legend(loc="upper center", bbox_to_anchor=(0.5, -0.12), ncol=3)
    save_figure(figure, title, output_path)
