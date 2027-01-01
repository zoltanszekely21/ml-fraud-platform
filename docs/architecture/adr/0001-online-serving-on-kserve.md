# 1. Online scoring on KServe

Decided: scoring runs on KServe (InferenceService CRD), on its own AKS node pool, with KEDA autoscaling on RPS.

## Why not Container Apps

This was actually my first instinct. Container Apps is simpler, scales to zero, per-second billing, and I'd shipped to it before. But:

1. There's no model serving abstraction. Blue/green via revision traffic-split works for code; it doesn't help when "the model artifact in MLflow got promoted" should drive a deploy. We'd build that glue ourselves.
2. The sibling platforms in this series (Capital Markets, Quant Risk) are AKS. Running ACA for one workload means two control planes to operate, which is operational overhead with no architectural payoff.
3. No clean GPU path if I later add a deep-learning variant.

ACA would be correct if I wanted "minimum viable serving". I don't — I want the platform shape to match a real production fraud stack, which is Kubernetes-native.

## Why not Azure ML managed endpoints

Tighter integration with the rest of Azure ML, sure. But:

- I'm self-hosting MLflow (see ADR-004) so I get nothing from the "all-Azure-ML" story
- Custom request middleware (feature lookups with fallback, custom audit, Datadog APM) ends up fighting the Azure ML abstraction
- Deploy iteration is slow. `az ml online-deployment update` takes minutes; KServe revision rollouts are seconds
- Cold-start on scale-to-zero is unpredictable enough that I don't want it on a latency-sensitive path

## What we give up with KServe

- More moving pieces: Knative Serving, cert-manager, Istio. Real install burden.
- Knative versioning drifts. We pin and upgrade quarterly.
- Operator skill required. Anyone on-call needs to understand the InferenceService → Knative Service → Knative Revision chain. There's a learning curve.

I'm OK with that. The blue/green semantics, the canary traffic-split as a first-class concept, and the consistency with the rest of the platform are worth it.

## Revisit if

KServe gets abandoned (unlikely, CNCF graduated), or the platform shrinks to a single model and the multi-model justification collapses.

Related: ADR-004 (MLflow), ADR-006 (Redis online store).
