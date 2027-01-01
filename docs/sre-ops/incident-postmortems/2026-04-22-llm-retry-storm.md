# Postmortem: 2026-04-22 — LLM retry storm

**Author**: zs (with input from ana)
**Status**: closed, PLAT-401 tracks remaining items

## TL;DR

SDK upgrade in a dependabot PR changed how `response_format` was serialized. The LLM started producing JSON that failed Pydantic validation on first attempt for ~94% of investigations. The structured-output retry path was succeeding silently, doubling input tokens. Cost monitor caught it. About $2,300 in excess Azure OpenAI charges over ~6 hours. No customer or reviewer-visible impact.

## Timeline (UTC)

```
2026-04-21 01:50   dependabot PR merged, container rebuilt, rolled out
2026-04-22 02:14   cost trending up
        04:30   2x baseline trips (ticket, not page) — on-call took it
        08:30   5x baseline trips (page)
        08:45   confirmed retry storm via llm_structured_output_retry_rate
        09:15   rolled back investigation-agent image to previous
        09:35   metrics normalized
        11:00   root cause identified in SDK diff
day +1
        04:00   real fix shipped (pin schema field-order in response_format)
```

## What was happening

The new SDK version emitted Pydantic schemas with a field-order requirement the LLM occasionally violated. First-attempt JSON failed Pydantic validation. The retry path injected "your previous response had a validation error" as context. Retried call usually succeeded.

End-to-end this meant:
- Investigations completing successfully (no user-visible problem)
- Schema-compliant reports landing in Postgres
- Each investigation burning roughly 2x input tokens

The cost monitor was the only signal that anything was wrong. Latency was fine because retries are fast. Quality was fine because retries succeeded.

## Why this took 4 hours longer than it should have

The 2x cost alert was a ticket, not a page. On-call acknowledged at 04:30 but didn't dig in. By the time the 5x alert paged at 08:30, the cost had compounded.

This was my call when we set up the alerting. The thinking was "cost isn't an outage, ticket is fine". Wrong call for this kind of spike — 2x sustained for hours is an outage of the cost budget, just on a different timescale. Pages now.

## Why dependabot landed it without anyone noticing

The PR was a minor version bump. Our CI runs unit tests but doesn't run the LLM evaluation suite on dependency PRs (it does on agent-code PRs). Cost is real to run the eval suite ($3-5 per run), so we'd scoped it out for dependency PRs. The cost of not running it on this one: $2,300. The eval suite goes on dep PRs that touch the investigation-agent image now. The math works the moment it catches one of these.

## Action items

| Item | Status |
|---|---|
| 2x cost alert → page (was ticket) | Done |
| LLM eval suite gates all dep update PRs touching the investigation-agent image | Done |
| Metric: tokens consumed by retries (separate from total tokens) | Done |
| Metric: per-investigation cost broken out by retry-count bucket | Done |
| Pin Pydantic schema field-order in `response_format` | Done |
| "Schema regression" check added to LLM eval suite | Done |
| Reference this in `runbooks/llm-cost-spike.md` (already has "retry storm" callout) | Done |
| Emergency LLM TPM throttle runbook + automation | Done |

## Lessons

**Dependency updates need the same gates as code.** Minor versions can change behavior. The eval suite is the only thing that would have caught this in PR review.

**Cost is a signal in itself.** This had no error, no latency, no quality regression. The only symptom was the bill. We need to take cost monitoring as seriously as latency monitoring, which means it gets to page on its own.

**Ticket vs page distinctions need calibration against business impact, not technical severity.** A 2x cost spike sustained for hours is materially worse than an isolated latency p99 hit. We weighted them backwards.

**Structured-output retries are not free.** The retry mechanism is a great safety net for occasional malformed outputs. It's a disaster when every request triggers it. Retry rate as a separate signal, not "did the request eventually succeed".

## What Microsoft said

Standard support response. No credits offered (this wasn't an Azure-side issue). Absorbed the $2,300.

## Personal note

I'd written off "dependency PRs trigger expensive eval suite" as overkill. This incident said otherwise. The pattern I should have applied earlier: anywhere the LLM's behavior could change, run the eval. Doesn't matter how the change got in.
