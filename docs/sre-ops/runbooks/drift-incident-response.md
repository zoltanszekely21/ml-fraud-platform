# Runbook: Drift incident response

## When to use

A drift alert has fired. This runbook covers the triage and response, *not* the routine drift-triggered retraining (which is automatic and doesn't require a human).

A drift alert fires when:

- Multiple consecutive drift events on the same feature in a short window
- Drift detected but the retraining loop is failing (training fails, candidate keeps being rejected)
- Drift on a critical feature that's part of the model's primary signal
- Target drift (label distribution shift), this is always paged because it indicates upstream changes

## Severity

- **P1:** Target drift OR drift on a feature in the top-5 importance list
- **P2:** Drift on multiple features simultaneously OR repeating drift after retraining
- **P3:** Single feature drift, handled by the automated loop (no page; ticket only if loop fails)

## Triage

1. **Look at the drift dashboard.** `https://app.datadoghq.com/dashboard/ml-lifecycle/drift`
   - Which features are drifting?
   - For how long?
   - Is the drift gradual or a step change?
2. **Check the loop status.**
   ```bash
   argo list -n ml-batch | grep training-
   ```
   - Is a training workflow running?
   - When was the last successful promotion?
3. **Check the source of drift.**
   - Pull the Evidently report linked from the alert: ~~~https://${BLOB}/drift-reports/<date>/<feature>.html
   - The report shows old vs. new distribution
   - Compare with upstream change announcements (was there a new merchant onboarded, a payment processor change, a regulatory change?)
4. **Check the production model's current performance metrics.**
   - Score distribution healthy?
   - Recent labeled-data metrics holding up?

## Decisions

### If drift is real and the loop is handling it

No action required beyond observation. Verify the loop completes within SLO (drift event → promotion within ~6 hours p50).

If the loop completes but the candidate is rejected by champion/challenger:

- Inspect the rejection reason in the audit log
- If subgroup regression: investigate which subgroup; possibly the drift is concentrated in one segment
- If overall metric regression: the drift may indicate a fundamentally different distribution (concept drift, not just covariate drift), escalate to ML team for a model-architecture review, not just retraining

### If drift is spurious

Sometimes a feature drifts because of an upstream bug, not a real distributional change. Examples:

- Feature computation bug deploys, producing zeros or invalid values
- Postgres replication lag causing stale lookups
- Schema change upstream changing a field's semantics

In these cases, **do not retrain on bad data.** Pause the retraining loop:

```bash
kubectl patch cronjob drift-monitor -n ml-batch -p '{"spec": {"suspend": true}}'
```

Fix the upstream issue. Then re-enable the monitor and let the loop run on clean data.

### If drift is real and the loop is failing

This is the worst case, the model is degrading and we cannot retrain. Triage:

- **Training fails:** Check Argo logs. Typical causes: data extraction timeout (Postgres slow query), HPO trial OOM, library version drift in the training container
- **Candidate consistently rejected:** Could mean the model architecture is no longer suitable (concept drift). Escalate to ML team.
- **Promotion fails after candidate is registered:** Issue is in model-promoter or KServe rollout. Check those services' health.

## Emergency mitigations (if retraining cannot proceed and the model is degrading)

These are escalation paths, not first-response actions:

1. **Raise the decision threshold.** If the model's precision is degrading, raise the threshold for "decline" to increase precision at the cost of more false negatives. Operational decision, requires Product + Risk sign-off.
2. **Add a manual review layer.** Route a larger fraction of borderline scores to human review until the model is fixed. Increases reviewer load but limits production impact.
3. **Disable the model and use a baseline.** If the model is producing dangerous outputs, fall back to a simple rule-based heuristic at the API edge. This is documented in `services/scoring-api/fallback_rules.py`. Requires incident commander approval.

## Communication

- **Status page** updated if production behavior is visibly impacted
- **Stakeholders notified** for P1/P2 incidents (Risk team, Product owner)
- **Postmortem** required if production impact was visible to customers or downstream systems

## Common causes

- **Holiday / weekend pattern shift**, transactional patterns shift around major holidays; baseline reference should expand to include comparable historical periods
- **New merchant onboarding**, large new merchant causes a step change in merchant-category distributions; mitigation: refresh reference dataset
- **Adversarial adaptation**, fraud patterns shift in response to model behavior; expected, retraining handles
- **Upstream system change**, payment processor changed how a field is reported; coordinate with upstream
- **Reference dataset stale**, the "expected" distribution was set months ago and no longer reflects normal; refresh

## Related

- `docs/ml-lifecycle/retraining-loop.md`
- `docs/ml-lifecycle/drift-detection-config.md`
