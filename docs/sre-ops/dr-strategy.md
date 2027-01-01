# Disaster recovery strategy

## Recovery objectives

| Scenario | RTO | RPO |
|---|---|---|
| Single AKS node failure | <5 min (automatic) | 0 |
| AKS cluster failure | 2 hours | 0 (recreate from IaC) |
| Single Azure service failure (Redis, Postgres) | 30 min (failover) | < 5 min |
| Regional Azure outage | 4 hours | < 15 min |
| Data corruption (logical) | 8 hours | depends on detection time |

## What's protected and how

### AKS cluster
- **Stateless.** All cluster state is reproducible from Terraform + Helm + Argo CD.
- **Backup approach:** None, recreation is faster than restore.
- **DR drill:** Terraform plan + apply in the secondary region quarterly.

### Postgres Flexible Server
- **Zone-redundant HA** in the primary region (automatic failover, ~60s).
- **Cross-region backups** stored in the paired region, encrypted with CMK.
- **PITR** enabled with 35-day retention.
- **DR drill:** Restore a backup to a separate server quarterly; verify data integrity against a known checksum set.

### Azure Cache for Redis
- **Premium tier with persistence** enabled (RDB snapshot every hour).
- **Geo-replication** to the paired region for the production tier.
- **DR posture:** If Redis is unavailable, the feature service falls back to Postgres. Acceptable performance degradation.
- **Recovery from snapshot:** ~30 minutes.

### MLflow tracking + model artifacts
- **Tracking metadata** is in Postgres, protected by Postgres DR.
- **Model artifacts** in Blob (RA-GZRS), geo-replicated automatically.
- **Recovery:** Postgres restore + Blob is already replicated. Tracking server is stateless and recreatable.

### Audit blobs
- **Immutable, RA-GZRS, CMK.** Cannot be deleted (even by an admin) within the retention window (7 years). The strongest data protection on the platform.
- **Recovery:** Geo-replicated; secondary copy available with read access during a regional failure.

### Event Hubs
- **Geo-DR pair** configured with manual failover.
- **In-flight events** may be lost during failover (up to ~15 min).
- **Recovery:** Manual failover triggered from the Service Bus / Event Hubs management UI.

### Azure OpenAI
- **No native cross-region failover** for Azure OpenAI resources (as of early 2026).
- **Mitigation:** Secondary OpenAI resource in the paired region, with separate quota. The agent client has retry-with-region-fallback logic.
- **Cost:** Doubles the OpenAI baseline cost. Acceptable for production.

### Azure AI Search
- **Standard S1 tier supports up to 12 replicas** for HA.
- **No native cross-region replication.** Index rebuild from the source corpus (in Blob) takes ~30 min for our corpus size.

## DR runbook (regional outage)

### Detection

1. Datadog primary region monitor goes silent → page on-call
2. Confirm: Azure Status Page indicates regional outage (cross-check via the Azure CLI and the Azure Status RSS feed)
3. Declare incident, notify stakeholders

### Failover

1. **Trigger Postgres geo-failover** via Azure CLI:
   ```
   az postgres flexible-server replica promote ...
   ```
2. **Trigger Event Hubs geo-failover** via the Azure CLI / portal
3. **Update DNS**, the application's public hostname has a Front Door profile pointing at both regions; promoting the secondary backend takes ~5 min to propagate
4. **Trigger Terraform apply** in the secondary region to bring up the standby AKS cluster:
   ```
   cd infra/terraform/envs/prod-dr
   terraform apply -auto-approve
   ```
5. **Argo CD bootstrap**, the standby cluster has Argo CD pre-installed; it pulls the platform Git repo and reconciles all workloads
6. **Update Azure OpenAI endpoint** in the agent's config (via Helm value override)
7. **Verify scoring API is responding** in the secondary region, synthetic check
8. **Verify investigation agent** can produce a report end-to-end

### Acceptance criteria

- Scoring API returning 2xx in the secondary region
- A test transaction event produces an investigation report end-to-end
- Datadog dashboards showing nominal traffic patterns in the secondary region
- No data inconsistency detected (cross-check between Postgres replica state and audit blob)

### Failback

Failback to the primary region is a controlled operation, done during a maintenance window once the primary region is healthy:

1. Re-establish Postgres replication primary → secondary (the roles are now swapped)
2. Let replication catch up
3. Verify no data inconsistency
4. Switch Front Door back
5. Decommission the secondary region's active workloads (scale to zero), keep the infrastructure for next time

## What's not protected

- **Single point of failure: Azure AD.** If Azure AD is down, Workload Identity fails and the platform cannot authenticate to Azure services. There is no useful mitigation; this is a regional+global Azure dependency that we accept.
- **Catastrophic data loss across both regions.** The 7-year audit blob retention is multi-region geo-replicated, but a catastrophic Azure Storage failure across both paired regions would be unrecoverable. Probability extremely low; mitigation would require multi-cloud, which is out of scope.
- **DNS provider failure.** Azure DNS is in the trust chain; multi-DNS is out of scope.

## DR drill schedule

- **Quarterly:** Restore a Postgres backup, verify integrity
- **Quarterly:** Terraform-plan the secondary region; confirm no drift
- **Annually:** Full regional failover drill (planned, off-hours)

Drills are documented in `docs/sre-ops/dr-drills/` (one file per drill, dated). After each drill, the runbook above is updated to reflect what was learned.
