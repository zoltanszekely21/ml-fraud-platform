# Model rollback

## When

- Auto-rollback fired during canary (page)
- Regression detected post-canary (ticket)
- Operator-initiated (planned, e.g. compliance, vendor advisory)

## If auto-rollback already fired

This is the most common path. Followup work:

1. Verify traffic is 100% on the previous revision:

   ```
   kubectl get inferenceservice fraud-scorer -n ml-serving -o yaml | grep -A 5 traffic
   ```

2. Verify the previous revision is healthy. Latency, error rate, score dist all nominal.
3. Pull the canary metrics that breached. Identify root cause.
4. Demote the bad model in MLflow:

   ```
   mlflow models transition --name fraud-scorer --version <bad> --stage Archived
   ```

5. Add a case from the bad model to next training run's eval set.
6. Postmortem required.

## Manual rollback during canary

If you see something the auto-rollback hasn't caught (business metric regression not in the watcher):

```
kubectl patch inferenceservice fraud-scorer -n ml-serving --type merge -p '
spec:
  predictor:
    canaryTrafficPercent: 0
'
```

Wait 60s for drain. Verify error rate normalized. Continue with steps 4-6 above.

## Manual rollback post-canary

The new revision is at 100% but regression is identified. Two options:

1. **Forward-fix**: train and promote a corrected model. Usually faster than rollback if the issue isn't immediate.
2. **Rollback to previous version**:

   ```
   mlflow models transition --name fraud-scorer --version <previous> --stage Production
   ```

   Triggers the standard promotion path. ~10-15min including canary. If immediate cutover needed:

   ```
   kubectl patch inferenceservice fraud-scorer -n ml-serving --type merge -p '
   spec:
     predictor:
       canaryTrafficPercent: 100
   '
   ```

   Skips canary, goes direct to 100% on the rollback model. **Incident commander approval only.**

## Verify after

- [ ] Latency p99 in SLO
- [ ] Error rate in SLO
- [ ] Score distribution stable vs baseline
- [ ] Downstream (investigation agent, audit) unaffected
- [ ] Model version tag in Datadog reflects the active version
- [ ] Audit log entry created

## Common causes (running list)

- Train-serve feature skew (feature changed in training, not in online feature service)
- Calibration regression (AUC-PR improved, calibration didn't — see 2026-03-14 postmortem)
- Label leakage (feature included future signal)
- Class imbalance shift between training data and recent production
- Library version mismatch (LightGBM training vs serving)

Related: `docs/ml-lifecycle/blue-green-deploys.md`, `docs/sre-ops/incident-postmortems/2026-03-14-model-calibration-regression.md`.
