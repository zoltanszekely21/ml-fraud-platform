# Classical ML evaluation strategy

## What we evaluate

Fraud scoring is a binary classification task with severe class imbalance (~0.5-2% positive class) and asymmetric costs (false negatives are much more expensive than false positives, but false positives at scale erode customer trust). The evaluation strategy reflects this.

## Metrics

### Primary metrics (the ones we optimize)

- **AUC-PR** (area under the precision-recall curve), the right summary metric for imbalanced binary classification. AUC-ROC is misleading at this class imbalance.
- **Precision at fixed recall** at four operating points: recall = 0.6, 0.7, 0.8, 0.9, gives a clear picture of the precision/recall trade-off curve where the business actually operates
- **Lift at top decile**, what fraction of positives are captured in the top 10% scored highest-risk; a simple intuitive business metric

### Calibration metrics (always tracked, gates promotion)

- **Brier score**, overall calibration quality
- **Expected Calibration Error (ECE)**, does `predicted probability = 0.7` actually correspond to 70% empirical positive rate?
- **Calibration plot**, visual gut-check, generated for every training run

Calibrated probabilities matter because downstream thresholding (decline above 0.95, review above 0.7) and expected-loss calculations depend on calibrated outputs. A model with high AUC-PR but bad calibration is worse than a slightly lower AUC-PR with good calibration.

### Business metrics

- **Expected loss per 1000 transactions** at the current decision threshold, direct dollar impact
- **Manual review rate**, % of transactions sent to human review at the current threshold; this drives investigation team cost

### Subgroup metrics (fairness guardrail)

For each defined subgroup, the primary metrics are computed separately:

- Age bucket (under 25, 25-40, 40-65, 65+)
- Geographic region
- Customer tenure (new account vs. established)
- Merchant category (top 10 + "other")

A model that's better on average but materially worse on a subgroup is **not** automatically promoted; it goes to human review. The threshold for "materially worse": precision at recall=0.7 drops by more than 10% relative within any subgroup.

## Evaluation windows

### In-training (cross-validation)
- 5-fold time-series cross-validation during training
- Folds are forward-chaining (no leakage from future to past)
- Used for hyperparameter optimization

### Held-out test
- Last 7 days of the training window, never seen during HPO or final training
- Used for the in-pipeline "evaluate" step
- This is what the candidate's metrics in MLflow refer to

### Champion/challenger
- Same 7-day held-out window scored by both champion and challenger
- The comparison is on the same data, so noise cancels

### Production shadow
- The deployed model's predictions are written to the audit log
- When labels arrive (5-14 days later), we can compute production metrics on real traffic
- Production metrics are tracked over time on a Datadog dashboard; deviations from offline-evaluation metrics indicate train-serve skew

## Data quality checks

Before training, the data extraction step runs a battery of data quality checks:

- **Label leakage:** features must be computable from data available at transaction time (no future leakage)
- **Class balance:** positive class rate within expected range (warning if drifted significantly from historical)
- **Feature coverage:** % of rows with non-null values for each feature, vs. baseline
- **Distribution checks:** for each feature, KS test vs. the reference distribution
- **Duplicate transactions:** ratio of exact-duplicate rows in the training window

If any check fails, training proceeds but the check failures are logged to MLflow and surface on the dashboard. Some failures (label leakage detected) automatically reject the resulting model.

## Calibration

LightGBM probabilities are typically well-calibrated for fraud-style datasets but not perfectly. We apply isotonic regression calibration as a post-processing step:

1. Train LightGBM on the training set
2. Hold out a calibration set (5% of training data, stratified by class)
3. Fit isotonic regression on (predicted probability → empirical positive rate)
4. Compose: final probability = isotonic(LightGBM(x))

The isotonic calibrator is part of the saved model artifact. KServe loads both.

## Champion/challenger evaluation in detail

The `model-promoter` runs this as a gated promotion check. The mechanics:

```python
def evaluate_challenger(champion, challenger, eval_df):
    metrics = {}
    for model_name, model in [("champion", champion), ("challenger", challenger)]:
        preds = model.predict_proba(eval_df.features)[:, 1]
        metrics[model_name] = {
            "auc_pr": auc_pr(eval_df.labels, preds),
            "precision_at_recall_70": precision_at_recall(eval_df.labels, preds, 0.7),
            "brier": brier_score(eval_df.labels, preds),
            "ece": expected_calibration_error(eval_df.labels, preds),
            "expected_loss_per_1k": expected_loss(eval_df.labels, preds, ...),
            "score_distribution_ks": ks_test(...),
            "subgroup_metrics": compute_subgroup_metrics(eval_df, preds),
        }
    return promotion_decision(metrics)
```

`promotion_decision` returns either `PROMOTE`, `REJECT`, or `SUSPEND` (the last when something needs human review). Logic is documented in `services/model-promoter/promotion_logic.py`.

## What we don't evaluate, and why

- **AUC-ROC.** With 1% positive class, ROC curves hug the upper-left and AUC-ROC is uninformative.
- **Accuracy.** Trivially achieves 98%+ by predicting "not fraud" on everything. Useless for imbalanced classification.
- **F1 at threshold = 0.5.** The threshold is a business decision; F1 at an arbitrary threshold tells you nothing about the model's actual usefulness across thresholds.
