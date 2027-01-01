# Security view

The boundaries and the controls that enforce them. STRIDE-flavored, with extra attention to the things that bite ML platforms specifically (PII at the LLM boundary, model artifact tampering, prompt injection).

## Trust boundaries, top to bottom

```
public internet
  ↓ TLS 1.3
App Gateway / Front Door (WAF, rate limiting)
  ↓ mTLS
AKS (private cluster, VNet-integrated)
  ↓ Istio mTLS between all pods
namespaces (default-deny network policies)
  ↓ Workload Identity, private endpoints
Azure managed services (Postgres, Redis, Key Vault, Blob, Event Hubs, AI Search)
  ↓ TLS + Workload Identity, no-retention configured
Azure OpenAI (the PII boundary)
```

The "PII boundary" line is the one I treat with most care. PII flows freely up to the investigation-agent pod. Inside the pod it gets redacted before any LLM call. The LLM only sees tokens. See ADR-009.

## Identity

Pod → Azure: Workload Identity with federated credentials. No client secrets in cluster.
Pod → pod: mTLS via Istio. Identity = Kubernetes ServiceAccount.
Human → Azure: AD with conditional access (MFA, device compliance).
Service mesh authz: default-deny, explicit AuthorizationPolicy per allowed flow.

## Secrets

Key Vault is source of truth. CSI Secrets Store Driver mounts them read-only into pods. Rotation: credentials quarterly, tokens monthly. Rotated secret revisions trigger pod restart.

No secret material in container images, env vars (other than transient `__secret_path__` references), or Git. Pre-commit (`detect-private-key`) + GH Actions (TruffleHog) gate the repo.

## Network

- AKS API server: private
- All Azure data services: Private Endpoints in cluster VNet
- Default-deny NetworkPolicies per namespace
- Egress filtered by Azure Firewall (OS package mirrors, container registries, Azure service FQDNs only)
- `llm` namespace: Azure OpenAI and AI Search FQDNs only

## Data protection

| Data | At rest | In transit |
|---|---|---|
| Customer PII (Postgres) | Azure-managed encryption with CMK | TLS 1.3 |
| Audit blobs | Immutable, RA-GZRS, CMK | TLS 1.3 |
| Model artifacts (Blob) | CMK | TLS 1.3, signed (Cosign) |
| Redis online cache | TLS, in-memory only | TLS |
| Event Hubs payloads | Service-managed | TLS |
| LLM prompts in transit to Azure OpenAI | n/a | TLS, PII redacted (ADR-009) |

CMK keys rotate annually. Audit blob retention: 7 years (regulatory). Encryption keys for Postgres are region-pinned, which means cross-region backups need the key to be recreated in the failover region as part of DR.

## Container image security

- Distroless Python base. No shell. Minimal CVE surface.
- Trivy gate in CI, fails on HIGH/CRITICAL.
- Cosign sign + verify. OPA constraint requires signed images (TODO — currently OPA enforces "image from ACR", verify-by-signature is on the roadmap).
- ACR Premium with content trust + quarantine mode.

## Admission policy

OPA Gatekeeper constraints (full list in `platform/security/opa-gatekeeper/`):

- no-privileged-pods
- no-host-namespace
- image-from-approved-registry
- no-latest-tag
- required-labels (app, version, team, cost-center)
- required-resource-limits (cpu+memory request+limit on every container)
- required-securityContext (runAsNonRoot, readOnlyRootFilesystem, drop ALL caps)
- required-network-policy (every namespace has at least one NetworkPolicy)

## Audit

- AKS audit → Azure Monitor → Log Analytics; retention 90d, archive to immutable blob for 7y
- Datadog audit trail for platform config changes
- MLflow audit: every promotion logged with actor, timestamp, source run, reason. Append-only at application level.
- Investigation report audit: per-LLM-call metadata (model, tokens, latency, cost, redaction tokens used). Prompt and response not persisted, only the structured report is.

## Top threats and what we do about them

| Threat | Mitigation |
|---|---|
| Prompt injection via merchant name | Field-level escaping before prompt construction; structured output schema constrains response shape; response checked for instruction hallmarks |
| Model artifact tampering | Cosign-signed artifacts; signature verified on KServe model load; Blob immutability |
| PII leakage in LLM logs | PII redaction at the boundary (ADR-009); Azure OpenAI configured for no-retention |
| Compromise of one service → lateral movement | Workload Identity per service; network policies; mTLS; no shared credentials |
| Insider downloading the registry | RBAC by AD group; audit logged; model artifacts can be watermarked for forensic ID |
| Adversarial inputs to scoring | Score distribution monitoring; auto-rollback if a model produces anomalous distributions |

Full threat model in `docs/security/threat-model.md`.

## What we accept

- The labeling pipeline. We trust it. Detection of label poisoning is via downstream symptoms (target drift), not prevention.
- Azure OpenAI's data handling. No-retention configured, but ultimately a third-party processing trust.
- The Azure managed services' own security. We configure them well; we trust Microsoft's platform.
- An insider with both AKS cluster-admin and Key Vault officer can exfiltrate. Mitigated by audit, separation of duties, AD conditional access. Determined insider with the right roles can still do damage. Detection > prevention here.
