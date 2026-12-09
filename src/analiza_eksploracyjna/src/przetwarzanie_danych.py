from dataclasses import dataclass
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.feature_selection import f_classif
from sklearn.model_selection import StratifiedKFold, train_test_split
from sklearn.preprocessing import LabelEncoder, StandardScaler

from ustawienia import DatasetConfig, DataSplitSettings

NO_SELECTION: str = "wszystkie cechy"
ANOVA_ONLY: str = "ANOVA"
ANOVA_WITH_CORRELATION_FILTER: str = "ANOVA + filtr korelacji"


@dataclass(frozen=True)
class PreparedDataset:
    feature_names: list[str]
    class_names: list[str]
    record_count: int
    removed_duplicate_count: int
    train_features: np.ndarray
    train_labels: np.ndarray
    test_features: np.ndarray
    test_labels: np.ndarray


@dataclass(frozen=True)
class FoldIndices:
    train_indices: np.ndarray
    validation_indices: np.ndarray


@dataclass(frozen=True)
class FeatureSelection:
    method: str
    feature_count: int
    correlation_threshold: float


@dataclass(frozen=True)
class FoldData:
    train_features: np.ndarray
    train_labels: np.ndarray
    validation_features: np.ndarray
    validation_labels: np.ndarray


def load_breast_cancer_wisconsin(input_dir: Path) -> pd.DataFrame:
    data_path = input_dir / "wdbc.data"
    if not data_path.exists():
        raise FileNotFoundError(f"Brak pliku z danymi: {data_path}")
    measures = [
        "radius",
        "texture",
        "perimeter",
        "area",
        "smoothness",
        "compactness",
        "concavity",
        "concave_points",
        "symmetry",
        "fractal_dimension",
    ]
    columns = ["id", "diagnosis"]
    for suffix in ["mean", "se", "worst"]:
        columns.extend(f"{measure}_{suffix}" for measure in measures)
    data_frame = pd.read_csv(data_path, header=None, names=columns)
    return data_frame.drop(columns=["id"])


def load_dry_bean(input_dir: Path) -> pd.DataFrame:
    data_path = input_dir / "Dry_Bean_Dataset.xlsx"
    if not data_path.exists():
        raise FileNotFoundError(f"Brak pliku z danymi: {data_path}")
    return pd.read_excel(data_path)


def load_dataset(config: DatasetConfig) -> pd.DataFrame:
    if config.key == "dry_bean":
        return load_dry_bean(config.input_dir)
    return load_breast_cancer_wisconsin(config.input_dir)


def prepare_dataset(
    config: DatasetConfig, data_split: DataSplitSettings, seed: int
) -> PreparedDataset:
    raw_data = load_dataset(config)
    data = raw_data.drop_duplicates()
    removed_duplicate_count = len(raw_data) - len(data)

    feature_names = [column for column in data.columns if column != config.class_column]
    features = data[feature_names].to_numpy(dtype=np.float64)

    label_encoder = LabelEncoder()
    labels = label_encoder.fit_transform(data[config.class_column]).astype(np.int64)
    class_names = [str(name) for name in label_encoder.classes_]

    train_features, test_features, train_labels, test_labels = train_test_split(
        features,
        labels,
        test_size=data_split.test_size,
        stratify=labels,
        random_state=seed,
    )
    return PreparedDataset(
        feature_names=feature_names,
        class_names=class_names,
        record_count=len(data),
        removed_duplicate_count=removed_duplicate_count,
        train_features=train_features,
        train_labels=train_labels,
        test_features=test_features,
        test_labels=test_labels,
    )


def split_into_folds(labels: np.ndarray, fold_count: int, seed: int) -> list[FoldIndices]:
    splitter = StratifiedKFold(n_splits=fold_count, shuffle=True, random_state=seed)
    folds: list[FoldIndices] = []
    for train_indices, validation_indices in splitter.split(np.zeros(len(labels)), labels):
        folds.append(FoldIndices(train_indices, validation_indices))
    return folds


def compute_anova_f_scores(features: np.ndarray, labels: np.ndarray) -> np.ndarray:
    f_scores, _ = f_classif(features, labels)
    return f_scores


def rank_feature_indices(features: np.ndarray, labels: np.ndarray) -> list[int]:
    f_scores = compute_anova_f_scores(features, labels)
    return [int(index) for index in np.argsort(-f_scores)]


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


def select_feature_indices(
    features: np.ndarray, labels: np.ndarray, selection: FeatureSelection
) -> list[int]:
    if selection.method == NO_SELECTION:
        return list(range(features.shape[1]))
    ranked_indices = rank_feature_indices(features, labels)
    if selection.method == ANOVA_WITH_CORRELATION_FILTER:
        ranked_indices = remove_correlated_features(
            features, ranked_indices, selection.correlation_threshold
        )
    if len(ranked_indices) < selection.feature_count:
        raise ValueError(
            f"Metoda '{selection.method}' zostawiła tylko {len(ranked_indices)} cech, "
            f"a potrzeba {selection.feature_count}. Zmniejsz liczbę cech w ustawienia.toml."
        )
    return ranked_indices[: selection.feature_count]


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
