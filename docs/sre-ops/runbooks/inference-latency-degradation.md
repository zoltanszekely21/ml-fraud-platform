# Runbook: Scoring inference latency degradation

## When to use

- p99 latency alert: scoring-api p99 > 100ms for 1-minute window, with 5x burn rate over 1h or 6x over 6h
- Latency dashboard shows sustained elevation

## Severity

- **P1 (page):** Multi-window burn-rate alert (per SLO doc)
- **P2 (ticket):** Single-window slow burn

## Triage in order

### 1. Identify whether it's network, compute, or downstream

Look at the trace breakdown for the scoring service in Datadog APM:

```
ingress       →  scoring-api   →  feature-service  →  model inference  →  audit write
  (network)        (compute)         (downstream)         (compute)         (downstream, async)
```

The trace shows which span has grown. The fix differs by location.

### 2. If feature-service span has grown

- **Redis hit rate dropping?** Check feature-service dashboard for cache hit rate. If hits are dropping, more requests are falling through to Postgres (slower path).
- **Postgres slow?** Check Postgres P99 query latency. If up, Postgres is the cause.

Common causes & responses:

| Cause | Response |
|---|---|
| Redis evictions due to capacity | Scale Redis up (Premium tiers have hot-resize); medium-term: review TTL / capacity |
| Postgres slow query (analyzer detected) | Apply missing index; review query plan; check `pg_stat_statements` |
| Postgres replication lag (if using read replica) | Wait for replica to catch up; if persistent, increase replica size |
| Network policy change recently deployed | Roll back the change; verify with `kubectl exec` test |

### 3. If model inference span has grown

- **Model file size suddenly larger?** A new model with more trees or larger artifacts may have slowed inference.
- **CPU throttling on the pod?** Check container CPU throttling metric. Increase resource limits.
- **Memory pressure causing GC?** Check container memory and GC time (for Python services, this is `prometheus_python_info.gc_pause_seconds`).

Responses:

| Cause | Response |
|---|---|
| Model genuinely slower (more trees, larger features) | Rollback to previous model; investigate why training produced a slower model |
| CPU throttling | Increase pod CPU limit; HPA may also need adjustment to scale on different signal |
| Memory pressure | Increase memory limit; investigate memory leak |

### 4. If ingress span has grown

- **App Gateway throttling?** Check App Gateway metrics for queued requests or capacity unit pressure.
- **TLS termination slow?** Rare, but if cert renewal happened recently, may indicate an issue.

### 5. If audit write or event publish has affected the synchronous path (shouldn't)

These are async / fire-and-forget. If they're affecting synchronous latency, something is wrong with the async machinery, the fire-and-forget buffer is full and pushing back into the main path.

Response: Identify why the buffer is filling. Usually means the downstream (Blob or Event Hubs) is unhealthy.

## Mitigations

### Immediate

- **Scale the scoring-api deployment up.** KEDA should be doing this automatically based on RPS, but if it's not keeping up:
  ```bash
  kubectl scale deployment scoring-api -n ml-serving --replicas=10
  ```
- **Bypass the new model (rollback).** If the latency increase coincides with a recent model deploy, rollback per `model-rollback.md`.
- **Increase circuit-breaker aggressiveness.** Fail fast on the feature-service path if it's degraded, falling back to default-feature behavior.

### Short term

- Profile the slow span; deploy a fix
- Scale the bottleneck component (Redis, Postgres replica, feature-service replicas)

### Long term

- Capacity planning review
- Optimize the slowest part of the trace

## Verification

- [ ] p99 latency back below 100ms
- [ ] No sustained burn-rate alerts firing
- [ ] Trace breakdown looks normal across all spans
- [ ] Cache hit rate, Postgres latency, model inference time all within historical norms

## Common cause catalog

1. Model file growth (more features, more trees) → inference time up
2. Feature service cache eviction storm → Postgres fallback hits → latency up
3. Postgres slow query after a schema change → all dependent paths slow
4. App Gateway capacity unit underprovisioned during traffic surge
5. Container CPU limits too low, throttling under load
6. Network policy change blocking a previously-allowed path (silent, manifests as timeouts)
