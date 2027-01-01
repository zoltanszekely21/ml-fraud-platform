# 4. MLflow self-hosted on AKS

Picking the model registry was the closest-to-binary decision in this stack.

Choice: **self-host MLflow on AKS** with Postgres for tracking metadata and Azure Blob for artifacts.

## The two-line argument

I'm not using Azure ML for training (ADR-005) or serving (ADR-001). Using only the Azure ML registry buys me a Microsoft-managed component, no synergistic benefit, and a registry URI scheme that locks me to Azure ML. Self-hosting MLflow is a known operational quantity at this scale and keeps the URI portable.

## What you give up self-hosting

- You own backups, upgrades, auth integration
- Tracking server availability matters for promotion flow (not for serving — KServe caches the artifact)

## What you gain

- Standard MLflow API. Every ML tool integrates with it.
- Same pattern as the sibling platforms (self-managed Kafka in Capital Markets, self-managed Ray in Quant Risk). I'd rather demonstrate "I can run model infrastructure" than "I called Microsoft's managed thing".

## Auth

MLflow's auth surface is thin. I front it with an Istio gateway doing Azure AD OIDC, mapping AD groups to MLflow permissions via a small sidecar that injects the user identity. The sidecar is ~150 lines, in `services/mlflow-auth-proxy/` (not implemented in this reference repo).

## Revisit

If MLflow goes unmaintained, or if Azure ML registry gets URI portability and full API parity, this gets re-opened.
