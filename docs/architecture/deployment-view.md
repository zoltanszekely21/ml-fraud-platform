# Deployment view

## Azure resource topology

```
Subscription
└── Resource Group: ml-fraud-prod
    ├── Virtual Network (10.0.0.0/16)
    │   ├── Subnet: aks-system (10.0.1.0/24)        , system node pool
    │   ├── Subnet: aks-ml-serving (10.0.2.0/24)    , KServe inference pods
    │   ├── Subnet: aks-ml-batch (10.0.3.0/24)      , Argo workflows, drift jobs
    │   ├── Subnet: aks-llm (10.0.4.0/24)           , investigation agent
    │   ├── Subnet: data-services (10.0.10.0/24)    , Postgres, Redis private endpoints
    │   └── Subnet: ai-services (10.0.20.0/24)      , Azure OpenAI, AI Search private endpoints
    │
    ├── AKS cluster (with Workload Identity, OIDC issuer enabled)
    │   ├── Node pool: system    (2-3 nodes, Standard_D4s_v5)
    │   ├── Node pool: ml-serving (2-10 nodes, Standard_D8s_v5)
    │   ├── Node pool: ml-batch   (0-5 nodes, Standard_D8s_v5, scales to zero)
    │   └── Node pool: llm        (1-5 nodes, Standard_D4s_v5)
    │
    ├── Azure Container Registry (Premium, geo-replicated)
    ├── Azure Key Vault (RBAC mode, soft-delete + purge protection)
    ├── Azure Postgres Flexible Server (zone-redundant HA)
    │   └── Databases: mlflow, feature_store, audit, investigations
    ├── Azure Cache for Redis (Premium, P2 tier, VNet integration)
    ├── Azure Storage Account (RA-GZRS, immutable blob containers for audit)
    ├── Azure Event Hubs Namespace (Standard, Kafka enabled)
    │   └── Hubs: transactions.raw, transactions.scored, transactions.flagged
    ├── Azure Service Bus Namespace (Standard)
    │   └── Topics: drift-detected, retraining-triggered, model-promoted, incident-declared
    ├── Azure OpenAI (S0)
    │   └── Deployments: gpt-4o-investigation (200k TPM), text-embedding-3-large (100k TPM)
    ├── Azure AI Search (Standard S1)
    │   └── Indexes: policies-v1, transactions-context-v1
    └── Datadog integration (cluster agent on AKS, Azure integration enabled)
```

## Node-pool design

Four node pools, each tuned for its workload:

### system
- **Purpose:** Cluster-critical pods only (CoreDNS, kube-proxy, CSI drivers, Datadog cluster agent, cert-manager, Istio control plane, OPA Gatekeeper)
- **Taints:** `CriticalAddonsOnly=true:NoSchedule`
- **Size:** 2-3 nodes, `Standard_D4s_v5` (4 vCPU, 16GB)
- **Why:** Isolates control plane from application workloads. Smaller nodes because we don't need much capacity here.

### ml-serving
- **Purpose:** Latency-sensitive scoring workloads (scoring-api, feature-service)
- **Taints:** `workload=ml-serving:NoSchedule` (pods must tolerate)
- **Size:** 2-10 nodes, `Standard_D8s_v5` (8 vCPU, 32GB)
- **Why:** Larger nodes for less per-pod network overhead. Stable capacity (`minNodes: 2`) to avoid cold-start. CPU-optimised because LightGBM inference is CPU-bound.

### ml-batch
- **Purpose:** Training workflows, drift detection jobs, model promotion job
- **Taints:** `workload=ml-batch:NoSchedule`
- **Size:** 0-5 nodes, `Standard_D8s_v5`, scales to zero
- **Why:** Bursty workload, scales to zero when idle. Latency-insensitive so cold-start is fine.

### llm
- **Purpose:** Investigation agent
- **Taints:** `workload=llm:NoSchedule`
- **Size:** 1-5 nodes, `Standard_D4s_v5`
- **Why:** Investigation pods are I/O-bound (network calls to Azure OpenAI), so smaller cheaper nodes are sufficient. Isolated from scoring so noisy-neighbor concerns from the LLM workload don't impact the scoring path.

## Network policies

Default-deny ingress and egress, then explicit allow-lists per namespace.

| Namespace | Ingress allowed from | Egress allowed to |
|---|---|---|
| `ml-serving` | `istio-system` (gateway) | `data-services` (Postgres, Redis), `mlflow` |
| `ml-batch` | `argo` (controller only) | Postgres, MLflow, Service Bus, Event Hubs |
| `llm` | `eventing` (Event Hubs consumer) | Azure OpenAI endpoint only, Azure AI Search, Postgres |
| `mlflow` | `ml-serving`, `ml-batch`, `mlflow-ui` (Istio gateway) | Postgres (mlflow database), Blob (artifacts) |
| `eventing` | Internal only | Event Hubs, Service Bus |

The `llm` namespace network policy is the strictest because it's the boundary where PII could potentially leak. Even DNS is restricted, pods use a sidecar DNS resolver that only resolves the allowed FQDNs.

## Environments

Three environments, each in its own Azure subscription:

### dev
- Single-zone, single AKS node per pool (cost optimization)
- Postgres Burstable tier, no HA
- Azure OpenAI quota: 50k TPM (sufficient for manual testing only)
- AI Search Free tier
- Datadog dev environment tag

### uat
- Single-zone, but realistic node counts
- Postgres GP_Standard_D2s_v3 with same-zone replica
- Azure OpenAI quota: 100k TPM
- AI Search Standard S1
- Datadog uat environment tag
- Full CI/CD pipeline target, used for integration tests

### prod
- Zone-redundant where Azure supports it
- Postgres GP_Standard_D4s_v3 with zone-redundant HA
- Azure OpenAI quota: 200k TPM (provisioned throughput unit considered for production-medium scale)
- AI Search Standard S1 with replicas for HA
- Datadog prod environment tag
- Geo-replication for the ACR and audit blob containers
- DR plan documented in `docs/sre-ops/dr-strategy.md`

## Identity and access

### Workload identity bindings

Each service has a Kubernetes ServiceAccount bound to an Azure AD application via federated credentials:

| ServiceAccount | Azure AD app | Permissions |
|---|---|---|
| `scoring-api-sa` | `sp-scoring-api-{env}` | Key Vault (read scoring secrets), Event Hubs producer on `transactions.flagged` |
| `feature-service-sa` | `sp-feature-service-{env}` | Redis (read/write), Postgres feature_store (read), Key Vault |
| `mlflow-sa` | `sp-mlflow-{env}` | Postgres mlflow (read/write), Blob artifacts (read/write), Key Vault |
| `training-orchestrator-sa` | `sp-training-{env}` | Postgres feature_store (read), MLflow (write), Service Bus consumer on `drift-detected` |
| `drift-monitor-sa` | `sp-drift-monitor-{env}` | Postgres audit (read), Service Bus producer on `drift-detected`, Blob (write reports) |
| `investigation-agent-sa` | `sp-investigation-{env}` | Postgres (read customer/txns, write investigations), Azure OpenAI, AI Search, Event Hubs consumer on `transactions.flagged`, Key Vault |
| `model-promoter-sa` | `sp-model-promoter-{env}` | MLflow (read/write), Service Bus producer on `model-promoted` |

### Secrets

All secrets live in Azure Key Vault. Pods access them via CSI Secrets Store Driver, which mounts them as files in the pod's filesystem. No secret material is written to environment variables or container images.

The CSI driver uses Workload Identity for Key Vault auth, no client secrets or certificates stored in the cluster.

## Disaster recovery

| Component | RTO | RPO | Strategy |
|---|---|---|---|
| AKS cluster | 4h | 0 | Recreate from Terraform; cluster is stateless |
| Postgres | 1h | 5min | Zone-redundant HA + cross-region backup; PITR enabled |
| Redis online store | 0 (graceful degradation) | n/a (cache) | Service degrades to Postgres fallback; full repopulation from offline within 1h |
| MLflow tracking | 4h | 1h | Postgres replication + Blob is GRS |
| Audit blob | 0 | 0 | Immutable, geo-replicated |
| Event Hubs | 1h | 5min | Geo-DR pair configured |
| Azure OpenAI | n/a | n/a | Failover to secondary region OpenAI resource; agent has retry with region fallback |

DR drills are documented in `docs/sre-ops/dr-strategy.md` and run quarterly.
