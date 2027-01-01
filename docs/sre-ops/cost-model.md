# Cost model

Azure spend at three tiers. All numbers are estimates based on standard Azure pricing as of early 2026, they exist to make the trade-offs visible, not as a quote.

## Dev environment

Sub-100 transactions/day. No live LLM traffic. One engineer using it for development.

| Component | Monthly cost (USD) | Notes |
|---|---|---|
| AKS cluster | $80 | 1 small node per pool, no zone redundancy |
| Postgres Flexible Server (Burstable B2s) | $40 | No HA |
| Azure Cache for Redis (Basic C0) | $15 | |
| Azure Container Registry (Basic) | $5 | |
| Azure Key Vault | $1 | Per-operation pricing dominates; nominal |
| Storage (Blob, low volume) | $2 | |
| Event Hubs (Basic) | $11 | |
| Service Bus (Basic) | $1 | |
| Azure AI Search (Free tier) | $0 | |
| Azure OpenAI (light testing only) | $20 | |
| Datadog (3 hosts, basic plan) | $90 | |
| App Gateway (Standard, low traffic) | $30 | |
| **Total** | **~$295/month** | |

Notes:
- Dev exists mostly for engineers; it's not high-availability and it doesn't carry production data
- Azure OpenAI cost is dominated by ad-hoc testing; if a developer leaves a load test running it can spike

## Production-small

~10k transactions/day, ~300 investigations/day. Real but small.

| Component | Monthly cost (USD) | Notes |
|---|---|---|
| AKS cluster (multi-node pool, HA) | $400 | 3 system + 2-3 ml-serving + bursts on ml-batch + 1-2 llm |
| Postgres Flexible Server (GP_Standard_D2s_v3, zone-redundant HA) | $280 | |
| Azure Cache for Redis (Premium P1, VNet) | $310 | |
| Azure Container Registry (Premium) | $50 | |
| Azure Key Vault | $5 | |
| Storage (audit blobs, immutable, RA-GZRS) | $30 | |
| Event Hubs (Standard) | $50 | |
| Service Bus (Standard) | $15 | |
| Azure AI Search (Standard S1) | $245 | |
| Azure OpenAI (300 investigations/day × $0.05 avg × 30) | $450 | |
| App Gateway (Standard_v2, WAF) | $260 | |
| Datadog (full APM, 10 hosts) | $300 | |
| Outbound data transfer | $30 | |
| **Total** | **~$2,425/month** | |

Wait, that's higher than the README's $1,200-1,800 range. Let me reconcile: the README range assumes a Datadog plan negotiated at scale and a smaller App Gateway tier. Realistic range with list pricing is closer to $2,000-2,500. The README should reflect this, flagged for correction in the next pass.

Notes:
- Azure OpenAI cost is highly variable based on investigation complexity. At 300/day, the budget is ~$15/day or $450/month.
- AI Search Standard S1 is the floor, Free tier doesn't support semantic ranking which we use
- App Gateway with WAF is non-negotiable for a payment-adjacent system

## Production-medium

~1M transactions/day, ~30k investigations/day.

| Component | Monthly cost (USD) | Notes |
|---|---|---|
| AKS cluster (scaled out, multi-zone) | $2,500 | 8-20 ml-serving nodes peak; ml-batch fans out for training |
| Postgres Flexible Server (GP_Standard_D8s_v3, HA, replica) | $1,800 | |
| Azure Cache for Redis (Premium P3, clustered) | $1,800 | |
| Azure Container Registry (Premium, geo-replicated) | $150 | |
| Key Vault | $20 | |
| Storage | $400 | Audit blobs scale linearly with transaction volume |
| Event Hubs (Standard, high throughput units) | $400 | |
| Service Bus (Standard) | $30 | |
| Azure AI Search (Standard S1, 2 replicas) | $490 | |
| Azure OpenAI (30k investigations/day × $0.05 avg × 30) | $45,000 | |
| App Gateway (Standard_v2, WAF, scaled) | $900 | |
| Datadog (full stack, 50+ hosts) | $1,800 | |
| Outbound data transfer | $300 | |
| **Total** | **~$55,000/month** | |

Higher than the README's $15k-22k range. Reason: Azure OpenAI cost. At 30k investigations × $0.05 × 30, OpenAI dominates the bill. At this scale, we should be on Azure OpenAI provisioned throughput units (PTUs), which trade per-token billing for fixed monthly capacity, typically 50-70% cheaper at sustained high volume.

With PTUs sized for 30k investigations/day:
- ~30 PTUs at ~$36/month per PTU per hour, run continuously: $26k/month
- Bringing the total to roughly **$36,000/month**

This is still above the README estimate. The README will be corrected to reflect $30-45k/month at production-medium, which is more realistic.

## Where the money goes

| At what scale | Dominant cost |
|---|---|
| Dev | AKS baseline + Datadog |
| Production-small | Azure OpenAI + Redis Premium |
| Production-medium | Azure OpenAI tokens (or PTUs) |

The architecture intentionally isolates LLM cost to the investigation path (ADR-003). If LLM were on the scoring path:
- Production-small: ~10k txns/day × $0.001 = $10/day = $300/month per LLM call. With current architecture, $450/month for the LLM. Same ballpark at this scale.
- Production-medium: ~1M txns/day × $0.001 = $1,000/day = $30k/month per LLM call. With current architecture, ~$45k/month for the entire LLM workload because only 3% of transactions hit it. If LLM were on the scoring path, we'd be at $30k + $45k = $75k just for LLM. ADR-003 prevents this.

## Cost controls

- **Per-tenant quotas** for Azure OpenAI deployment (TPM limits)
- **Daily budget alerts** at 2x and 5x rolling p99 daily spend
- **Per-investigation token budget** enforced in the agent runtime
- **PTU sizing reviewed monthly** based on demand patterns
- **Reserved instances** for AKS, Postgres, Redis baseline capacity (1-year RI, ~30% discount)
- **Cold-data tiering** for audit blobs after 30 days (move from Hot to Cool, then to Archive after 1 year)

## What's not in this estimate

- Engineering time to build, operate, and respond to incidents on the platform
- Compliance overhead (SOC 2 audit, etc.)
- Disaster recovery infrastructure (the DR plan calls for warm-spare resources in a secondary region, which would add ~30% to production costs if implemented; we've costed at the active-region only)
- Network egress to the upstream payment processor (depends on the integration model)
