# Runbook: Retraining loop stuck

## When to use

- Alert: "No successful promotion for 90 days"
- Alert: "3+ consecutive rejected candidates"
- Alert: "Drift event unprocessed for >2 hours"

These indicate the closed-loop retraining has stalled. The platform is no longer self-healing in response to drift.

## Severity

- **P2:** Loop stuck for hours but model is still performant
- **P1:** Loop stuck AND drift is real AND model performance is degrading

## Triage

### 1. What's the state of the loop?

```bash
# Argo workflows: any training runs running, failed, or queued?
argo list -n ml-batch -A | grep training

# Service Bus: are drift events backing up?
az servicebus topic subscription show \
  --resource-group ml-fraud-prod \
  --namespace-name ml-fraud-sb \
  --topic-name drift-detected \
  --name retraining-trigger-sub \
  --query countDetails

# MLflow: recent candidates and their statuses
mlflow runs search \
  --experiment-id 1 \
  --filter "tags.candidate = 'true'" \
  --order-by "start_time DESC" \
  --max-results 10
```

### 2. Common stuck states

**A. Drift events queued but no workflow starting**

The `training-orchestrator` controller is failing to consume events.

- Check pod logs: `kubectl logs -n ml-batch deploy/training-orchestrator`
- Common cause: Workload Identity / Service Bus auth misconfigured after a credential rotation
- Common cause: Service Bus throttling because the consumer is too slow

**B. Workflow starts but fails repeatedly**

Argo workflow is failing at some step.

- Check workflow status: `argo logs -n ml-batch <workflow-name>`
- Common causes:
  - Data extraction times out (Postgres slow query, network policy)
  - HPO trial OOM (recent resource limit reduction, or larger feature set)
  - MLflow tracking server unreachable (network policy, MLflow pod down)
  - Container image pull failure (ACR auth, new image not pushed)

**C. Workflow succeeds but candidates rejected**

The training completes, model is registered, but `model-promoter` keeps rejecting.

- Pull the rejection reasons from the audit log:
  ```sql
  SELECT model_run_id, rejection_reason, created_at
  FROM model_promotion_audit
  WHERE outcome = 'REJECTED'
  ORDER BY created_at DESC
  LIMIT 10;
  ```
- Common patterns:
  - AUC-PR consistently lower than champion → drift is too severe for the current model architecture
  - Subgroup regression → data quality issue on a specific subgroup
  - Calibration regression → label leakage suspected
  - Score distribution KS-test breach → systematic shift the model can't track

**D. Candidate accepted but promotion (deploy) failing**

Model passes promoter but doesn't make it into KServe.

- Check GitOps reconciler logs
- Check KServe InferenceService events
- Common cause: image build for new model failed (the model bundling pipeline)

### 3. Decision tree

```
Loop stuck
│
├─ Drift events queued, no workflow → A
│
├─ Workflow failing at a step → B
│
├─ Workflow succeeding, candidates rejected → C
│   │
│   ├─ Rejection reason: regression on metrics
│   │  → Investigate: is the rejection correct?
│   │     - If yes: ML problem, model needs architectural review
│   │     - If no (rejection is overly strict): tune promotion thresholds
│   │
│   └─ Rejection reason: data quality (subgroup regression, etc.)
│      → Investigate the data pipeline; the model may be correctly rejecting
│        bad training data
│
└─ Workflow succeeds, promotion fails → D
```

## Mitigations

### If loop is stuck and model performance is still healthy

Don't panic. Take time to fix the loop properly. The model isn't degrading.

### If loop is stuck AND model performance is degrading

Manual override path:

1. **Manual training run** with known-good parameters (last successful training run, with current data):
   ```bash
   argo submit -n ml-batch training-pipeline.yaml \
     --parameter data_window=last_30_days \
     --parameter hpo_trials=20
   ```
2. **Manual promotion** if needed (bypassing the automatic promoter):
   ```bash
   model-promoter promote --version <candidate_version> --override
   ```
   This requires elevated AD role and is fully audited.
3. **Investigate the loop failure** in parallel, manual override is a temporary unblock, not a fix.

## Recovery

After the immediate issue is resolved:

- Drain the backlog of drift events (some may no longer be relevant; the latest is the most important)
- Verify the loop runs end-to-end on a synthetic drift event
- Reset the "time since last promotion" metric

## Postmortem

Required if the loop was stuck for >24 hours, even if no production impact. The loop is the platform's most important operational property; outages of it are root-cause-worthy.

## Common cause catalog

1. Workload Identity rotation broke a downstream component
2. Image build pipeline broken; new images not appearing in ACR
3. Postgres slow query making data extraction time out
4. Concept drift too severe for current model architecture (loop running fine, but candidates legitimately worse)
5. Schema change in upstream data broke feature engineering
6. MLflow tracking server unreachable due to network policy update
