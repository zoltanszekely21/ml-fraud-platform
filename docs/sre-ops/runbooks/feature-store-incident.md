# Runbook: Feature store incident

## When to use

- Alert: feature-service latency p99 > 15ms
- Alert: feature-service Redis fallback rate > 5% (normally 0)
- Alert: feature-service Postgres fallback rate > 1% (normally near 0)
- Alert: feature freshness > 5 minutes (stale features online)

Feature store issues cascade to scoring SLO. Treat with urgency.

## Severity

- **P1 (page):** Feature service unhealthy AND scoring SLO at risk
- **P2 (ticket):** Feature service degraded (fallback path working, latency elevated)
- **P3:** Freshness alert only (online features drifting behind offline source)

## Triage

### 1. What's failing?

Three things can go wrong:

- **Redis tier failing or slow** (cache hit path slow)
- **Postgres fallback failing** (cold reads broken)
- **Streaming materializer behind** (features stale)

Datadog dashboard `feature-store/health` shows all three at once.

### 2. Quick health checks

```bash
# Redis health
kubectl exec -n ml-serving deploy/feature-service -- \
  redis-cli -h fraud-redis-prod.redis.cache.windows.net --tls ping

# Postgres health
kubectl exec -n ml-serving deploy/feature-service -- \
  pg_isready -h fraud-postgres-prod.postgres.database.azure.com

# Materializer lag (check via streaming materializer service metrics)
kubectl exec -n ml-batch deploy/streaming-materializer -- \
  curl -s localhost:8080/metrics | grep "lag_seconds"
```

## Decision tree

### Redis slow or down

If Redis is unreachable from feature-service:

1. **Verify network connectivity** (NetworkPolicy hasn't changed, Private Endpoint healthy)
2. **Verify Redis tier health** via Azure portal, is it under memory pressure, CPU pressure, or in failover?
3. **Failover Redis** if needed:
   ```bash
   az redis force-reboot \
     --name fraud-redis-prod \
     --resource-group ml-fraud-prod \
     --reboot-type SecondaryNode
   ```
4. **Confirm fallback is healthy**, if Postgres path is also healthy, the platform serves but with degraded latency

If Redis is reachable but slow:

- Check Redis client list for runaway clients
- Check Redis memory usage; eviction policy is `allkeys-lru` by default, if evicting too aggressively, scale up the tier
- Check connection pool exhaustion on feature-service side (pool size in `services/feature-service/config.py`)

### Postgres slow on fallback path

When Postgres path is being exercised more (Redis miss rate up), Postgres becomes the bottleneck.

- **Slow query?** `pg_stat_statements`, identify the slow query, add an index if missing
- **Connection pool exhausted?** PgBouncer (if configured) or client-side pool, increase pool size
- **Replication lag?** If reading from a replica, lag may cause stale data; check the replica's lag metric

### Streaming materializer behind

Features are stale because the materializer can't keep up with the event stream.

- Check materializer pod CPU/memory, scale up if pegged
- Check Event Hubs consumer lag, how far behind?
- Common cause: a downstream dependency in the materializer (a calculation that hits Postgres) is slow
- Mitigation: temporary acceptance of staleness, or scale materializer replicas horizontally

## Mitigations

### Immediate

- **Increase circuit-breaker timeout** for feature-service calls, fail faster, fall back to defaults, preserve scoring SLO at the cost of model accuracy temporarily
- **Scale feature-service** replicas, KEDA should do this automatically based on RPS
- **Failover Redis** if the primary is unhealthy

### Short-term

- Add the missing index
- Tune the connection pool
- Tune Redis memory eviction policy

### Long-term

- Capacity planning: are we sized correctly for current traffic?
- Pre-warm strategy for cold features (predict cache misses ahead of time for known customer access patterns)

## Verification

- [ ] Feature service latency p99 < 15ms
- [ ] Redis fallback rate near 0%
- [ ] Postgres fallback rate < 1%
- [ ] Feature freshness within budget
- [ ] Scoring API SLO unaffected or recovered

## Common cause catalog

1. Redis tier capacity exceeded → evictions → cache miss rate up
2. Postgres slow query after a schema change
3. Streaming materializer pod OOM under load
4. Connection pool exhaustion (config drift)
5. NetworkPolicy change blocking a previously-allowed path
6. Workload Identity credential rotation broke Postgres auth
