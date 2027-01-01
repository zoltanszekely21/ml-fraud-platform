# SLOs

How "healthy" is defined for the platform. These are also how I'd decide where to spend engineering time: an SLO with margin doesn't need work; one under threat does.

Dev and UAT don't have SLOs, just functional tests. These are all prod.

## scoring-api

**Latency**: 99% of 1-minute windows have ≥99% of requests under 100ms, over a 28-day window. Error budget: 1% of windows, roughly 4 hours per 28 days.

**Availability**: 99.9% of requests return 2xx (excluding 4xx caller errors), over 28 days. Error budget: ~40min per 28 days.

**Score distribution stability** (correctness proxy): score-distribution PSI vs the moving 7-day baseline, computed hourly. Target: PSI ≤ 0.15 over a rolling 28-day window. When it breaches, the drift-triggered retraining loop fires — this isn't strictly an outage but it's tracked.

Burn rates I alert on (Google SRE multi-window pattern):
- Page: 14.4x burn over 1h, OR 6x over 6h
- Ticket: 3x over 24h, OR 1x over 72h

## feature-service

Latency: 99% of gRPC requests under 15ms.
Availability: 99.95%. (Higher than scoring because feature-service failure cascades. The Postgres fallback path is essential to this SLO.)

## investigation-agent

Latency: 99% under 5 minutes; 50% under 30 seconds. Long tail is acceptable by design — reviewers operate on a different timescale than the agent.
Success rate: 99% of consumed events produce a successfully-persisted report.

Cost: daily LLM token cost ≤ 2x p99 rolling baseline. This is a soft SLO — it's a budget alert, not an outage signal. Sudden cost spikes trigger investigation per the runbook. I made it page after the 2026-04-22 incident.

## MLflow

99.9% availability. Registry outages don't directly impact scoring (KServe caches the artifact) but they block promotion and rollback. A 4h outage is OK; longer requires escalation.

## drift-monitor

Freshness: prediction-drift check within last 90 minutes, feature-drift check within last 28 hours. Stale = the retraining trigger is delayed. Tracked separately from scoring SLOs.

## Retraining loop

Drift-event-to-promoted: p50 < 6h, p95 < 24h (when a promotion happens — rejected candidates don't count).

Promotion-or-rejection-within-48h success rate: 95% over 28 days. Failures here mean the loop is stuck (training failed, eval infra broken).

## Composite

"Customer-facing healthy" = all customer-facing SLOs (scoring latency, scoring availability) in their error budget. Used for the status page and for whether to allow risky platform changes (no canary rollouts when scoring is burning budget).

## How I use these

- Error budget exhausted → freeze risky changes until recovered
- Multi-week trend down even if not exhausted → engineering investment
- Multi-month stable with budget left over → safe to take more risk (faster canary, more aggressive autoscaling)

Quarterly review. Targets consistently hit get tightened. Targets consistently missed either get fixed in the system or formally relaxed with rationale.
