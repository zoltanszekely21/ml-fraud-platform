# 8. Evidently AI for drift detection

CronJob runs Evidently as a Python library. Outputs go to Datadog as custom metrics, to Blob as HTML reports, and to Service Bus as `DriftDetected` events that the training orchestrator consumes.

## Versus the alternatives

- **Azure ML data drift**: limited metrics, output format is Azure ML-specific, integration benefits don't apply because we're not using Azure ML elsewhere
- **Roll our own**: PSI, KS, JS divergence are settled math. Reinventing wastes time, and rebuilding the drift report visualization is a real chunk of work for no gain.

Evidently is open-source, actively maintained, batteries-included for the metrics we need, generates HTML reports that are actually readable, and integrates cleanly with Datadog via a small adapter.

## Configuration choices that matter

- **PSI threshold = 0.2** for retraining trigger. Standard convention. Calibration procedure in `docs/ml-lifecycle/drift-detection-config.md`.
- **Reference dataset refreshes on each model promotion**, pinned to the model's training data. Drift is measured against the distribution the model was trained on, not an arbitrary recent window.
- **Some features excluded from triggering retraining** (e.g. `transaction_hour_of_day` naturally drifts with day-of-week patterns). Still tracked on the dashboard for visibility.

Threshold values are starting points and need calibration with real labeled data. If 0.2 frequently triggers retrains that produce rejected candidates, it's too aggressive. If the model degrades before crossing 0.2, it's too conservative.

## Revisit

If Evidently becomes unmaintained or shifts to a non-OSS license.
