# Architecture entry point

The full architecture is in [`docs/architecture/`](./docs/architecture/).
This file is the 60-second orientation.

## What this is
A reference architecture for a real-time fraud detection ML platform with an
LLM-powered investigation copilot, on Azure (AKS / MLflow / Azure OpenAI).

## The five layers
1. **Sources** — payment events, customer data, policy docs
2. **Ingestion** — Event Hubs (data) + Service Bus (operational events)
3. **Compute** — scoring-api, feature-service, training-orchestrator,
   drift-monitor, investigation-agent, model-promoter — all on AKS
4. **Storage** — MLflow registry (Postgres + Blob), Redis online features,
   Postgres offline features, Azure AI Search vector index, immutable audit
   blob
5. **Operations** — Datadog, GitHub Actions, Terraform, OPA Gatekeeper

## The four flows
1. **Online scoring** — sync, sub-100ms p99
2. **Investigation** — async, 30s typical, LLM-powered
3. **Training** — drift-triggered, Argo Workflows
4. **Model deployment** — blue/green via KServe canary

## The ten ADRs
See [`docs/architecture/adr/`](./docs/architecture/adr/) for the full list
and the "why" behind each major choice.

## Start reading
- [`README.md`](./README.md) — full README with status, NFRs, cost model
- [`docs/architecture/overview.md`](./docs/architecture/overview.md) — what
  the platform does and why it's shaped the way it is
- [`docs/sre-ops/runbooks/`](./docs/sre-ops/runbooks/) — how it's operated
