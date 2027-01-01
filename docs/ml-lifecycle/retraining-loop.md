# Retraining loop

The drift-triggered retraining loop is the central operational pattern of this platform. It is the difference between "we have a model" and "we have a system."

## Loop diagram

```
              ┌─────────────────────────────────────────────┐
              │                                             │
              ▼                                             │
 ┌─────────────────────┐                                    │
 │ scoring-api         │ writes audit blobs + Datadog       │
 │ (production model)  │ metrics on every request           │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐  CronJob: hourly (predictions)     │
 │ drift-monitor       │           daily (features)         │
 │ (Evidently)         │                                    │
 └──────────┬──────────┘                                    │
            │ if PSI > threshold                            │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ Service Bus:        │                                    │
 │ drift-detected      │                                    │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ training-           │                                    │
 │ orchestrator        │ submits Argo Workflow              │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ Argo Workflow       │ extract → features → HPO →         │
 │ (training)          │ train → evaluate → register        │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ MLflow              │ candidate tagged                   │
 │ (registry)          │                                    │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ model-promoter      │ champion vs. challenger eval       │
 │                     │                                    │
 │                     │ ┌─ pass → promote to Production    │
 │                     │ └─ fail → log rejection, alert     │
 └──────────┬──────────┘                                    │
            │ if passed                                     │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ GitOps reconciler   │ updates InferenceService manifest  │
 └──────────┬──────────┘                                    │
            │                                               │
            ▼                                               │
 ┌─────────────────────┐                                    │
 │ KServe              │ canary rollout                     │
 │                     │ ├─ pass → 100% traffic ────────────┘
 │                     │ └─ fail → automatic rollback
 └─────────────────────┘
```

## Why a loop, not a script

A training script you run after a Slack message saying "I think the model is drifting" is not MLOps. It's a brittle process that breaks at the first vacation, the first re-org, the first late incident. The loop is the artifact.

The loop's properties that matter:

- **Closed.** The drift signal triggers the action that responds to it. No human in the trigger path.
- **Gated.** A bad candidate doesn't reach production. Champion/challenger evaluation is automatic and conservative.
- **Reversible.** Every promotion can be rolled back automatically via KServe canary, and manually via the model-promoter CLI.
- **Audited.** Every step writes to an append-only audit table with the actor (system or human), the trigger, the input, and the outcome.

## Champion/challenger evaluation

The promotion gate. Implemented in `model-promoter`.

### Inputs
- Champion model: the current `Production` model in MLflow
- Challenger model: the just-registered candidate
- Evaluation window: the most recent 7 days of fully-labeled transactions (label lag is acceptable for evaluation; we wait for it)

### Tests
1. **AUC-PR.** Challenger must be at least as good as champion (delta ≥ 0)
2. **Precision at fixed recall.** At recall = 0.7, precision must be at least as good as champion
3. **Calibration.** Brier score and ECE must not regress by more than 5%
4. **Expected loss.** Computed at the current decision threshold; challenger must be ≤ champion
5. **Subgroup stability.** Performance across customer segments (age bucket, geography bucket, merchant category) must not regress by more than 10% in any segment, this is the fairness guardrail
6. **Score distribution.** KS test between challenger and champion score distributions; if D-statistic > 0.15, flag for human review (large shifts may be legitimate but warrant inspection)

### Outcomes
- All tests pass → promote
- Any test fails → reject; log the failure to the audit table; do not page (rejection is normal, not an incident)
- Test 6 alone triggers (large distribution shift but other metrics fine) → suspend; page on-call ML engineer for review

## Rate limiting

- A maximum of one promotion per day, regardless of how many drift events fire
- A 4-hour cooling-off after any rollback before another promotion can occur
- Manual override available via a `model-promoter` CLI flag, with audit trail

## Failure modes

| Failure | Behavior |
|---|---|
| Drift detected but no recent labels | Skip evaluation cycle; alert with "stale ground-truth labels" warning |
| Training workflow fails | Drift event remains unprocessed; alert fires; investigation needed |
| Candidate rejected on test 1 (worse than champion) | Normal, log to audit, no alert |
| Candidate rejected on test 5 (subgroup regression) | Page ML on-call, possible data quality issue |
| Promotion succeeds but KServe canary rollback triggers | Postmortem required, production model still healthy on the old revision |
| GitOps reconciler stuck | Manual intervention; the registry and the cluster have diverged |

## Observability for the loop

Datadog dashboard `ml-lifecycle/retraining-loop` shows:

- Time since last drift event, by feature
- Time since last successful promotion
- Time since last rejected candidate
- Current champion model: version, registered at, training data window
- Loop end-to-end latency (drift → promoted) over time

Alerts:

- **No successful promotion for 90 days**, possibly stuck loop, even if no drift
- **3+ consecutive rejected candidates**, data quality issue or pathological hyperparameter space
- **Drift event unprocessed for >2 hours**, orchestrator backlog or workflow failures
- **Rollback triggered post-promotion**, paging, requires postmortem
