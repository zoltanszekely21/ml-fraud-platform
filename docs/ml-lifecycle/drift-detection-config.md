# Drift detection configuration

## What we detect

Three categories, each with its own cadence and threshold.

### Prediction drift (hourly)

The distribution of `score` values produced by the model in the last hour vs. a rolling 7-day reference window.

- **Metric:** Population Stability Index (PSI) on a 10-bin equal-frequency histogram
- **Threshold:** PSI > 0.2 = drift
- **Action:** Publish `DriftDetected` event with `category=prediction_drift`, `subject=score`

### Feature drift (daily)

For each monitored feature, the distribution today vs. the rolling 30-day reference.

- **Metric:** PSI for numeric, Chi-squared for categorical
- **Thresholds:** PSI > 0.2 for numeric; Chi-squared p-value < 0.01 for categorical
- **Monitored features:** All input features. The full list is in `services/drift-monitor/monitored_features.yaml`. Some features (e.g. timestamp components) drift naturally and are excluded from triggering retraining, but still tracked for visibility.
- **Action:** If any non-excluded feature drifts, publish `DriftDetected` with `category=feature_drift`, `subject=<feature_name>`

### Target drift (daily, lagged)

Once labels are available (typically 5-14 days post-transaction), the fraud rate in that labeled window vs. the rolling 90-day fraud rate.

- **Metric:** Two-proportion z-test for the difference in fraud rates
- **Threshold:** p-value < 0.01 AND absolute difference > 0.5 percentage points
- **Action:** Publish `DriftDetected` with `category=target_drift`

## Why PSI thresholds at 0.2

The standard guidance is:
- PSI < 0.1: no significant change
- 0.1 ≤ PSI < 0.2: moderate change, worth monitoring
- PSI ≥ 0.2: significant change, action warranted

We use 0.2 as the retraining trigger threshold and 0.1 as a "warning" threshold (no action, but visible on the dashboard). These are starting values, in a real production deployment, they should be calibrated against labeled retraining outcomes:

- If 0.2 frequently triggers retrains that produce candidates rejected by champion/challenger, the threshold is too aggressive
- If the model materially degrades before 0.2 is crossed, the threshold is too conservative

The calibration procedure is in `procedures/calibrate-drift-thresholds.md` (planned).

## Reference dataset versioning

The "reference" distribution against which drift is measured is a deliberate choice:

- **Rolling reference:** Last N days of production data. Simple but allows slow drift to creep in unnoticed.
- **Fixed reference:** A specific snapshot, refreshed only at retraining time. Catches all drift but may not reflect "expected" patterns that have legitimately shifted.

We use a **fixed reference rotated on each successful model promotion.** When a new model is promoted, the reference dataset for that model is set to the training dataset itself. This ties drift detection to the model, we're measuring "is production deviating from what this specific model was trained on" rather than "is production deviating from an arbitrary recent window."

Reference datasets are stored in Blob (`reference-datasets/{model_run_id}/`) and tagged with the MLflow run ID of the model they correspond to.

## Excluded features

Some features are monitored but excluded from triggering retraining:

| Feature | Why excluded |
|---|---|
| `transaction_hour_of_day` | Naturally drifts with day-of-week patterns; not a meaningful retraining signal |
| `transaction_day_of_week` | Same |
| `merchant_category_seasonal_score` | Designed to vary seasonally; drift here is intended |

These are still tracked on the dashboard so an engineer can see them shift; they just don't fire retraining.

## Configuration source

The full config lives in `services/drift-monitor/config/drift-config.yaml`. Changes go through code review and an automated test that simulates known-drift and known-stable datasets to validate threshold behaviour.
