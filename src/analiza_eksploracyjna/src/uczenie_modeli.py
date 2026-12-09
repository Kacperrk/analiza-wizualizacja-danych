import time
from dataclasses import dataclass, field

import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score, f1_score, log_loss, precision_score, recall_score
from sklearn.neural_network import MLPClassifier

from przetwarzanie_danych import (
    FeatureSelection,
    FoldData,
    FoldIndices,
    PreparedDataset,
    prepare_fold,
)
from ustawienia import MlpSettings, RandomForestSettings

METRIC_NAMES: list[str] = ["accuracy", "precision", "recall", "f1"]


@dataclass
class LearningCurve:
    steps: list[int] = field(default_factory=list)
    train_loss: list[float] = field(default_factory=list)
    validation_loss: list[float] = field(default_factory=list)
    train_accuracy: list[float] = field(default_factory=list)
    validation_accuracy: list[float] = field(default_factory=list)


@dataclass(frozen=True)
class FoldResult:
    curve: LearningCurve
    metrics: dict[str, float]
    training_seconds: float


@dataclass(frozen=True)
class CrossValidationResult:
    average_curve: LearningCurve
    metric_means: dict[str, float]
    metric_deviations: dict[str, float]
    training_seconds_mean: float
    training_seconds_deviation: float


def compute_metrics(true_labels: np.ndarray, predicted_labels: np.ndarray) -> dict[str, float]:
    return {
        "accuracy": float(accuracy_score(true_labels, predicted_labels)),
        "precision": float(
            precision_score(true_labels, predicted_labels, average="macro", zero_division=0)
        ),
        "recall": float(recall_score(true_labels, predicted_labels, average="macro")),
        "f1": float(f1_score(true_labels, predicted_labels, average="macro")),
    }


def add_curve_point(
    curve: LearningCurve,
    step: int,
    model: MLPClassifier | RandomForestClassifier,
    fold: FoldData,
) -> None:
    train_probabilities = model.predict_proba(fold.train_features)
    validation_probabilities = model.predict_proba(fold.validation_features)
    curve.steps.append(step)
    curve.train_loss.append(
        float(log_loss(fold.train_labels, train_probabilities, labels=model.classes_))
    )
    curve.validation_loss.append(
        float(log_loss(fold.validation_labels, validation_probabilities, labels=model.classes_))
    )
    curve.train_accuracy.append(
        float(accuracy_score(fold.train_labels, train_probabilities.argmax(axis=1)))
    )
    curve.validation_accuracy.append(
        float(accuracy_score(fold.validation_labels, validation_probabilities.argmax(axis=1)))
    )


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


def average_curves(curves: list[LearningCurve]) -> LearningCurve:
    return LearningCurve(
        steps=curves[0].steps,
        train_loss=np.mean([curve.train_loss for curve in curves], axis=0).tolist(),
        validation_loss=np.mean([curve.validation_loss for curve in curves], axis=0).tolist(),
        train_accuracy=np.mean([curve.train_accuracy for curve in curves], axis=0).tolist(),
        validation_accuracy=np.mean(
            [curve.validation_accuracy for curve in curves], axis=0
        ).tolist(),
    )


def summarize_folds(fold_results: list[FoldResult]) -> CrossValidationResult:
    metric_means: dict[str, float] = {}
    metric_deviations: dict[str, float] = {}
    for metric_name in METRIC_NAMES:
        values = [fold_result.metrics[metric_name] for fold_result in fold_results]
        metric_means[metric_name] = float(np.mean(values))
        metric_deviations[metric_name] = float(np.std(values, ddof=1))
    training_times = [fold_result.training_seconds for fold_result in fold_results]
    return CrossValidationResult(
        average_curve=average_curves([fold_result.curve for fold_result in fold_results]),
        metric_means=metric_means,
        metric_deviations=metric_deviations,
        training_seconds_mean=float(np.mean(training_times)),
        training_seconds_deviation=float(np.std(training_times, ddof=1)),
    )


def cross_validate(
    dataset: PreparedDataset,
    folds: list[FoldIndices],
    selection: FeatureSelection,
    model_settings: MlpSettings | RandomForestSettings,
    seed: int,
    record_curve: bool,
) -> CrossValidationResult:
    class_labels = np.arange(len(dataset.class_names), dtype=np.int64)
    fold_results: list[FoldResult] = []
    for fold_indices in folds:
        fold = prepare_fold(dataset, fold_indices, selection)
        if isinstance(model_settings, MlpSettings):
            fold_result = train_mlp_on_fold(
                fold, model_settings, class_labels, seed, record_curve
            )
        else:
            fold_result = train_random_forest_on_fold(fold, model_settings, seed, record_curve)
        fold_results.append(fold_result)
    return summarize_folds(fold_results)
