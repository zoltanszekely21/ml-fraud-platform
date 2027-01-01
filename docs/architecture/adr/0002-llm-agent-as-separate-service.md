# 2. Investigation agent is a separate service

The scoring API returns in <100ms. The investigation agent takes 15-60s end-to-end with a long tail when Azure OpenAI throttles. These don't belong on the same deployment.

Two services, async coupling via Event Hubs. When scoring flags a transaction (score over the review threshold), it publishes a `TransactionFlagged` event. The investigation agent is an independent consumer with its own deployment lifecycle, scaling profile, node pool, and SLOs.

## Why I rejected the single-service path

I genuinely thought about putting both behind one FastAPI app with two endpoints. It's simpler. It's wrong here because:

1. **Coupled deploys**: a prompt change ships scoring code. Scoring is on the payment processor's hot path; I want zero unnecessary churn there.
2. **Coupled scaling**: LLM requests hold connections/memory for tens of seconds. Under sustained investigation load, the scoring tail latency degrades even with async/await.
3. **Coupled SLOs**: 99.9%/100ms and "best-effort <5min" don't share a dashboard meaningfully.
4. **Coupled cost attribution**: scoring cost scales with transactions, LLM cost scales with flagged transactions. Same APM service obscures this.

The Event Hubs boundary also makes "add another consumer" trivial — analytics sink, regulatory reporting, a different model — without touching scoring.

## What we pay for the separation

Two CI/CD pipelines (mitigated with reusable GitHub Actions workflows), distributed tracing across the boundary (W3C trace context in event properties; Datadog auto-instruments this), and a reviewer UI that polls/subscribes for "investigation ready" rather than receiving it inline. The last point is fine because human review happens minutes to hours after scoring, not synchronously.

## Revisit

If Azure OpenAI tail latency drops below ~2s reliably (it won't anytime soon), the SLO argument weakens. But the deploy/scale/cost-attribution arguments stand independently.

Related: ADR-003 (classical for scoring), ADR-007 (no agent framework), ADR-010 (Event Hubs vs Service Bus).
