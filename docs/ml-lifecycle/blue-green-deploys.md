# Blue/green model deploys

KServe handles model deployments declaratively. A model promotion changes the `predictor.model.storageUri` field of the `InferenceService` resource; KServe reconciles by creating a new revision and traffic-splitting between revisions.

## Lifecycle of a deploy

```
t=0    candidate promoted to Production in MLflow
t=10s  GitOps reconciler detects registry change
t=15s  reconciler updates InferenceService manifest in platform Git repo
t=30s  Argo CD detects change, applies to cluster
t=45s  KServe creates new revision; image pull, model download, container start
t=2-3m new revision passes readiness probe
t=3m   KServe routes 10% of traffic to new revision (canary)
t=3-33m metrics monitoring; 30-min canary window
t=33m  if all metrics within bounds, full cutover; old revision drained
t=38m  old revision scaled to zero
```

## Canary metrics

During the canary window, the following metrics are compared between the new revision and the previous revision:

| Metric | Threshold (relative) | Action on breach |
|---|---|---|
| Error rate | > 2x previous | Auto-rollback |
| p99 latency | > 1.5x previous | Auto-rollback |
| Score distribution PSI | > 0.15 vs. previous | Auto-rollback + page |
| Throughput | < 0.5x previous | Investigate (could be valid drop in traffic) |
| Memory usage | > 1.5x previous | Investigate |

Auto-rollback is implemented by a Datadog monitor that watches the canary metrics and, on breach, calls a webhook that updates the `InferenceService` to send 0% to the canary revision.

## Why 10% / 30min defaults

- **10%** because at our production-small volume (~120 RPS), 10% gives roughly 720 transactions/minute through the new revision, which is enough to get statistical signal on error rate and latency within 30 minutes
- **30 minutes** because score distribution drift takes longer to manifest than error/latency issues, and we want enough samples to compare distributions reliably

For production-medium scale, the canary window can be shortened (5-10 minutes) because signal arrives faster.

## Manual override

A platform engineer can:

- **Skip canary entirely** (`kserve patch ... --traffic-split new=100`), discouraged but available for incident response (e.g. rolling back a bad model fast)
- **Hold at canary indefinitely** for investigation
- **Increase canary percentage** for higher-throughput evaluation

Every manual action is audited.

## Failure modes

| Failure | Behavior |
|---|---|
| New revision image pull fails | KServe keeps the old revision serving 100%; Datadog alert |
| New revision starts but readiness probe fails | KServe keeps old revision; alert |
| New revision passes readiness but errors on first traffic | Canary metric breach triggers auto-rollback |
| Score distribution shifts during canary | Auto-rollback + page |
| Auto-rollback webhook fails | Datadog alert escalates; manual intervention required |
| Old revision scaled to zero before canary fully validated | Cannot happen, KServe holds old revision through canary window |

## Why not full automated rollout without canary

We considered this. Two reasons it's wrong here:

1. **Model errors aren't always errors.** A model that's overfit or that learned a spurious feature can return correct-shaped responses with badly wrong scores. Only score distribution monitoring catches this, and that takes time and traffic to validate.
2. **Champion/challenger evaluation runs offline.** It's a real check but it's not a substitute for canary in production. There are always production-vs-eval differences (data freshness, feature service latency, traffic mix) that only show up in real traffic.

## Why not progressive delivery beyond 10%

We considered staged rollouts (10% → 30% → 60% → 100%). For this platform's traffic volume, the additional stages don't buy meaningful information, by the time 10% has validated for 30 minutes, we have enough signal to commit. For higher-volume platforms, multi-stage canary is worth it; here it's complexity for diminishing return.
