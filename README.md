# ml-fraud-platform

Reference architecture for a real-time card-not-present fraud detection system on Azure, with an LLM investigation copilot. Built as a portfolio project. Nothing here is actually deployed — running it would cost roughly $2-3k/month and I'm not paying that to keep a demo alive.

This is the fourth in a series I built to work through different sides of platform/MLOps engineering. The others:

- [primary-markets-devops-platform](https://github.com/zoltan-szekely/primary-markets-devops-platform) — AWS/EKS, focus on issuance lifecycle and release engineering
- [capital-markets-event-platform](https://github.com/zoltan-szekely/capital-markets-event-platform) — Azure/AKS, focus on streaming and backpressure
- [quant-risk-analytics-platform](https://github.com/zoltan-szekely/quant-risk-analytics-platform) — Azure/AKS/Ray, focus on distributed batch numerical compute

This one is the ML/AI runtime piece: training pipelines, model registry, drift-triggered retraining, low-latency online inference, and an LLM-powered investigation agent. Read alongside the others or standalone, your call.

## Why I built this

I wanted to work through the operational shape of an ML platform end to end. Drift detection that actually triggers retraining; a model registry I can rollback against; an LLM that doesn't live on the scoring hot path because it can't. Most "MLOps demos" stop at "we trained a model and called it from FastAPI". I wanted the loop closed and the operational artifacts (runbooks, postmortems, SLOs) to be the deliverable, not the model.

## What's in here

```
docs/
  architecture/    overview, ADRs, data flow, deployment, security
  ml-lifecycle/    training pipeline, drift, retraining loop, blue/green
  llm/             agent design, RAG
  evaluation/      classical ML + LLM eval strategies
  security/        threat model, PII handling
  sre-ops/         SLOs, cost, DR, runbooks, postmortems
  model-cards/     per-model accountability

infra/             Terraform (modules + dev/uat/prod compositions)
platform/          AKS-level config: RBAC, network policies, KEDA, KServe,
                   MLflow, Argo, Datadog, OPA Gatekeeper
charts/            Helm chart per service (7 services)
services/          service skeletons (FastAPI / workers)
pipelines/         GitHub Actions
contracts/         OpenAPI + event JSON Schemas
reference-data/    example payloads, sample policy doc
```

Doc-to-code ratio is deliberately weighted toward docs. That's the part of platform engineering that travels.

## Stack

Azure, AKS, Terraform, Helm, KServe, Argo Workflows, MLflow (self-hosted), Azure Cache for Redis (online features), Azure Postgres (offline features + tracking + audit), Evidently AI, Azure OpenAI, Azure AI Search, Event Hubs + Service Bus, Datadog, GitHub Actions with Trivy/Checkov/SonarQube, OPA Gatekeeper, KEDA, Workload Identity, Key Vault + CSI Secrets Store.

I picked stable, opinionated defaults and documented why in the ADRs. The interesting choices (and the rejected alternatives) are in `docs/architecture/adr/`.

## What's signal vs. what isn't

Signal:
- The ADRs. They're the "why" and what I'd defend in a review.
- The runbooks. They're what I'd reach for at 3am.
- The two postmortems. They show how I'd handle an incident.
- The retraining loop docs. The closed-loop pattern is the actual differentiator vs. "we trained a model".

Not signal (for an interview):
- Skeleton service code. It compiles, has tests, isn't a production-quality service.
- Terraform that I haven't applied against a real subscription. It's reviewable but unproven.
- The model itself is illustrative. In a real deployment this would be replaced with something trained on actual transaction history.

## NFRs I'm targeting (documented, not measured)

| | Target |
|---|---|
| Scoring p99 latency at edge | < 100ms |
| Scoring availability | 99.9% monthly |
| Scoring throughput | 500 RPS sustained, 3000 RPS burst |
| Online feature freshness | < 60s for transaction-derived features |
| Investigation latency | p99 < 60s typical, best-effort < 5min |
| Drift detection cadence | hourly on predictions, daily on features |
| Model rollback | < 5min incident-to-rollback |
| PII at LLM boundary | redacted before crossing |

Details and the SLO definitions in `docs/sre-ops/slos.md`.

## Cost (estimated, list pricing)

- Dev: ~$300/mo
- Production-small (~10k txn/day): ~$2.4k/mo
- Production-medium (~1M txn/day): ~$36k/mo with PTUs, ~$55k without

LLM tokens dominate at production-medium. ADR-003 explains why the architecture keeps LLM off the scoring hot path so this cost scales with flagged transactions (2-5% of traffic) rather than full volume.

Full breakdown in `docs/sre-ops/cost-model.md`. The README's previous numbers underestimated; I corrected them after pricing this against real Azure list rates.

## Reading order

If you've got 10 minutes: this README, then `docs/architecture/adr/0000-index.md`, pick one ADR.

If you've got 30 minutes: add `docs/architecture/overview.md` and `docs/ml-lifecycle/retraining-loop.md`.

If you're doing a deep review: read the postmortems first. They tell you more about how the system actually behaves than the architecture docs do.

## Status

This is a reference architecture, not a deployed system. The Terraform compiles. The Helm renders. The OpenAPI validates. The service skeletons start. None of that means it works end-to-end against real Azure. The architectural reasoning is the artifact.

## License

MIT.
