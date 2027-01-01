# Model Card: fraud-scorer-v1

## Overview

| Field | Value |
|---|---|
| Model name | `fraud-scorer` |
| Version | 1.0.0 (illustrative, production version reflects training run ID) |
| Type | Binary classifier (gradient-boosted trees, LightGBM) |
| Output | Calibrated probability ∈ [0, 1], higher = more likely fraud |
| Training data | Last 90 days of transactions with confirmed fraud/non-fraud labels |
| Owner | ML Platform team |
| Deployment | KServe `InferenceService` in the `ml-serving` namespace |
| Status | Reference implementation; production version retrained per drift-triggered loop |

## Intended use

- **Intended:** Score card-not-present transactions in real time to identify candidates for declining or for human review. Used as one signal in a multi-signal decision system.
- **Not intended:** Standalone decision authority. Categorical fraud determination. Use on card-present transactions (different feature distribution). Use on chargeback prediction (different label).

## Inputs

The model takes a feature vector of ~30 engineered features, computed from:

- Current transaction attributes (amount, merchant category, currency, timestamp components)
- Customer aggregate statistics (30-day average amount, 30-day transaction count, declined rate)
- Velocity features (transactions in last 1h, 24h, 7d)
- Merchant features (merchant risk score, merchant transaction history)
- Geographic features (city-level, distance from customer's typical pattern)

PII fields (name, email, phone) are **not** features. Customer ID is used to retrieve aggregates but is not itself a feature in the model.

Full feature list: `services/scoring-api/features/feature_set_v1.py`.

## Output

```
score: float ∈ [0, 1]    # calibrated fraud probability
model_version: str        # MLflow run ID + stage
prediction_id: str        # UUID for tracing
features_version: str     # which feature definition produced this
```

## Performance (held-out evaluation, last successful candidate)

Numbers below are illustrative; production model metrics are tracked in MLflow.

| Metric | Value |
|---|---|
| AUC-PR | 0.71 |
| Precision at recall = 0.7 | 0.82 |
| Precision at recall = 0.9 | 0.51 |
| Lift at top decile | 6.8x |
| Brier score | 0.018 |
| ECE | 0.012 |

### Subgroup performance

| Subgroup | AUC-PR | Precision@recall=0.7 |
|---|---|---|
| Under 25 | 0.69 | 0.78 |
| 25-40 | 0.72 | 0.83 |
| 40-65 | 0.71 | 0.83 |
| 65+ | 0.66 | 0.74 |
| New account (<30 days) | 0.74 | 0.86 |
| Established account | 0.70 | 0.81 |

The "Under 25" and "65+" subgroups have somewhat lower performance, which is documented and monitored. Targeted improvements are tracked as platform tickets.

## Limitations

1. **Trained on historical patterns.** Novel fraud patterns will be missed until enough labeled examples accumulate and the model is retrained. Drift detection partially compensates by catching distribution shifts early.
2. **Label lag.** Labels arrive 5-14 days after the transaction. Production metrics on recent transactions are necessarily lagged.
3. **Calibration drift.** Even when discrimination (AUC-PR) holds, calibration can degrade. Monitored explicitly.
4. **Subgroup performance.** Documented above; not at production-promotion-blocking level, but a known area for improvement.
5. **Adversarial robustness.** Not formally evaluated. Adversaries adapting their patterns is expected to manifest as drift, which triggers retraining.

## Failure modes in production

- **Model fails to load**, KServe routes to previous revision; alert fires
- **Inference returns NaN**, Defaulted to a configured fail-safe high-risk score; alert fires (this would be a serious bug)
- **Inference is slow**, p99 monitoring alerts; canary auto-rolls back if a new revision is slower
- **Score distribution shifts**, Drift monitor catches; retraining triggered

## Update cadence

- **Minimum:** Weekly retrain (scheduled)
- **Triggered:** Within 24h of a drift event
- **Maximum:** One promotion per day (rate-limited)

## Ethical considerations

- **False positive cost.** A wrongly-flagged transaction may inconvenience the customer or be declined. Subgroup metrics are tracked to detect disparate impact.
- **False negative cost.** A missed fraud transaction has direct monetary loss.
- **Human-in-the-loop.** Above the human review threshold, the model only flags, humans decide. The decision authority sits with the reviewer, not the model.
- **Transparency to affected customers.** A customer whose transaction is declined receives a notification with a non-technical reason and a recourse path; the platform does not disclose the model's specific score to end customers.

## Reproducibility

Every production model has an MLflow run ID that pins:

- Code commit SHA
- Training data hash
- Feature definitions version
- Hyperparameters
- Random seed

Running `services/training-orchestrator/reproduce.sh <run_id>` reproduces the model bit-for-bit.

## Contact

`ml-platform@example.com` (placeholder for the responsible team in a real deployment).
