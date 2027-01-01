# Architecture overview

## What the platform does

Three concrete things:

1. **Score transactions** at sub-100ms p99, returning a calibrated fraud probability and a routing decision (approve / review / decline).
2. **Investigate flagged transactions** with an LLM agent that drafts a report for the SOC reviewer — pulling context from customer history, related transactions, and policy documents.
3. **Keep the model honest over time** via drift detection, automated retraining, champion/challenger gating, and blue/green deploys with auto-rollback.

The third is the part most "ML demos" skip. It's the part this platform is actually about.

## Five layers, one AKS cluster

```
   Sources          Ingestion              Compute                   Storage              Operations
   ──────────       ─────────────          ────────────────────      ──────────────       ─────────────
   Transactions     Event Hubs             scoring-api (KServe)      Feature store        Datadog
   Customer data                           feature-service           (Redis online +
   Policy docs      Service Bus            training-orchestrator      Postgres offline)    GitHub Actions
                    (ops events)           (Argo Workflows)
                                           drift-monitor             Model registry       Terraform / Helm
                                           investigation-agent       (MLflow on
                                           model-promoter             Postgres + Blob)    OPA Gatekeeper
                                                                     AI Search index
                                                                     Audit blob (immutable)
```

Diagrams in `diagrams/` (currently empty — see TODO.md).

## The four flows

### Online scoring (sync, <100ms p99)
Caller → scoring-api → feature-service (Redis, Postgres fallback) → inference → response. Audit blob write is fire-and-forget; flagged-event publish is fire-and-forget. Returns the score and the decision.

Details in `data-flow.md`.

### Investigation (async, ~30s typical)
Event Hubs `transactions.flagged` → investigation-agent → parallel tool calls (customer history, related txns, policy retrieval) → PII redaction → Azure OpenAI structured output → PII rehydration → Postgres. Reviewer UI polls/subscribes.

### Training (drift-triggered or scheduled)
drift-monitor → Service Bus `drift-detected` → training-orchestrator submits Argo Workflow → extract → engineer features → HPO → train → evaluate → register in MLflow as candidate.

### Model deployment (blue/green via KServe)
model-promoter passes a candidate → MLflow stage = Production → GitOps reconciler updates InferenceService manifest → KServe rolls out → 10%/15min canary → 100% or auto-rollback.

## Why one cluster

Same reason as the sibling platforms: one control plane, one observability fan-in, one network policy surface. Node-pool isolation (`system`, `ml-serving`, `ml-batch`, `llm`) gives us workload separation without the cost of three clusters.

What we accept: a control-plane outage affects everything. Mitigated by AKS uptime SLA and by the platform's ability to fail open on scoring with a default decision (currently still under debate, see FIXME in scoring-api/main.py).

## Identity and security

- All pod-to-Azure-service auth uses Azure AD Workload Identity. No static secrets, no service principal credentials in the cluster.
- All pod-to-pod auth uses Istio mTLS.
- All secrets live in Key Vault and are projected via CSI Secrets Store Driver.
- The `llm` namespace has the strictest egress: only Azure OpenAI and Azure AI Search FQDNs. No DNS to public resolvers. PII boundary discipline is in `docs/security/pii-handling.md`.

## What this is not

- Not a deployed platform. Reference architecture only.
- Not a multi-tenant ML platform. One model family, one LLM agent. Multi-tenancy adds quotas, fairness scheduling, namespace-per-tenant complexity that doesn't belong in this scope.
- Not a research platform. Training happens via versioned workflows, not interactive notebooks. Research belongs upstream.
- Not real-time learning. All learning is batch. Online learning is a different architecture and a different set of problems (concept drift, leakage, reward shaping) — not the right starting point.
