# Training pipeline

## Overview

Training is an Argo Workflow that takes a snapshot of recent transactions and produces a new candidate model in MLflow. It runs:

- On a fixed schedule (weekly minimum, configurable)
- Triggered by a `DriftDetected` event from `drift-monitor`
- Manually via `argo submit -f train.yaml --parameter ...`

A training run is a DAG of containerised steps, each with its own resource requirements and failure semantics. The full workflow takes 30-90 minutes depending on hyperparameter search size and dataset volume.

## DAG

```
extract-data ──► engineer-features ──► hpo (fan-out N) ──► train-final ──► evaluate ──► register
                                                                                          ▲
                                                                            audit-data ───┘
```

### extract-data

- Pulls the training window (default: last 90 days) from Postgres
- Joins transactions with the labeling system to get fraud/non-fraud labels
- Writes the raw dataset to Azure Blob with a deterministic versioned path (`training-data/{run_id}/raw.parquet`)
- Computes a data hash and registers it with MLflow for lineage

### engineer-features

- Imports the shared `features` Python module (the same one used by the online feature service)
- Materialises features for the training window
- Writes the engineered dataset to Blob (`training-data/{run_id}/features.parquet`)
- Logs feature statistics (mean, std, missing rate) to MLflow

### hpo (hyperparameter optimization)

- Optuna with TPE sampler, 30 trials
- Each trial is an Argo Workflow step (parallelism via `withParam`)
- Search space defined in `services/training-orchestrator/hpo_config.py`
- Metric: cross-validated AUC-PR on a 5-fold time-series split
- Best trial's hyperparameters written to the workflow's artifact store

### train-final

- Trains LightGBM with best hyperparameters on the full training set
- Logs training loss curves, feature importances to MLflow
- Pickles the model to the workflow's artifact store

### audit-data

- Runs in parallel with `train-final` (doesn't block)
- Computes detailed dataset statistics, label drift vs. the previous training run, class imbalance metrics
- Generates an HTML data card and uploads to Blob; linked from the MLflow run

### evaluate

- Tests the candidate against a held-out window (last 7 days, never seen during training)
- Tests against the current production model on the same held-out window for head-to-head comparison
- Computes: AUC-PR, precision at fixed recall (0.6, 0.7, 0.8, 0.9), lift at top decile, calibration error (Brier score, ECE)
- Computes business metric: expected loss per 1000 transactions at the current decision threshold
- Generates evaluation plots (PR curve, calibration plot, lift chart) and uploads to Blob

### register

- Logs the model to MLflow with all metadata: hyperparameters, all metrics, training data hash, code commit SHA, feature definitions version, training duration
- Tags the run as a `candidate` (not `Production`, promotion is a separate, gated step)
- Hands off to `model-promoter` via a `CandidateRegistered` event on Service Bus

## Resource requirements per step

| Step | CPU | Memory | Duration |
|---|---|---|---|
| extract-data | 2 | 8GB | 5-15 min |
| engineer-features | 4 | 16GB | 10-30 min |
| hpo (per trial) | 4 | 8GB | 5-15 min |
| train-final | 8 | 32GB | 5-15 min |
| audit-data | 2 | 8GB | 5-10 min |
| evaluate | 4 | 16GB | 5-10 min |
| register | 1 | 2GB | <1 min |

Steps run on the `ml-batch` node pool, which scales from zero. A full workflow consumes roughly $10-30 in Azure compute depending on HPO trial count.

## Failure handling

- Step failures retry up to 3 times with exponential backoff (Argo native)
- Persistent failures fail the workflow and alert via Datadog
- Partial workflow failures don't pollute the registry (registration only happens after evaluate succeeds)
- If a workflow is killed mid-run, the in-progress data is left in Blob with the `run_id` prefix; a janitor CronJob cleans up orphaned data older than 7 days

## Reproducibility guarantees

A training run can be reproduced from the MLflow run metadata alone:

1. The `code_commit_sha` tag identifies the exact source
2. The `data_hash` tag identifies the input dataset (stored in Blob)
3. The `features_version` tag identifies the feature definition used
4. The hyperparameters are logged

A `reproduce.sh` script in the training-orchestrator service takes an MLflow run ID and reproduces the exact training that produced it. Used in postmortems to verify the model's behaviour.
