"""Drift detection configuration. Source of truth for thresholds."""
from dataclasses import dataclass

@dataclass(frozen=True)
class DriftConfig:
    prediction_psi_threshold: float = 0.2
    feature_psi_threshold: float = 0.2
    feature_chi2_p_value_threshold: float = 0.01
    target_zproportion_p_value_threshold: float = 0.01
    target_min_absolute_diff_pp: float = 0.5

    excluded_features: tuple[str, ...] = (
        "transaction_hour_of_day",
        "transaction_day_of_week",
        "merchant_category_seasonal_score",
    )
