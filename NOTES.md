# Notes

Running notes file. Not curated. If something here graduates to a real doc it gets moved out.

---

**MLflow auth proxy**: the sidecar that does AD OIDC → MLflow user injection is mentioned in ADR-004 but not actually in the repo. Need to either (a) build it, (b) move to a more honest description in the ADR. Probably (b) for now since the reference architecture is the artifact.

**Streaming materializer**: referenced in the feature-store runbook and the deployment-view doc. Not in `services/`. Same situation as MLflow auth proxy. Treating these as known gaps; calling them out in the README's "status" section.

**KServe + Istio**: tested locally with kind+istio+kserve, the whole stack starts. Have not validated against a real AKS yet. The bootstrap order in `kserve-install-notes.md` matches what worked locally.

**Postgres extensions**: the Terraform tries to enable `pg_stat_statements`, `pg_trgm`, `uuid-ossp`. Azure Postgres Flexible Server requires these to be in the allowlist parameter, which we set. Worth checking this actually applies on first apply — saw something weird in another project where the parameter was set but extensions weren't installed.

**Redis Premium**: minimum capacity tier with VNet integration is P1 (~$310/mo). For dev I'm using Basic without VNet, which means dev pods reach Redis over the public endpoint with TLS. Not great but acceptable for a dev environment that has no real data.

**Datadog cost**: list pricing in the cost-model is for the standard plan. Real ent customers negotiate. The cost-model has the unadjusted numbers because that's what a hiring reader can reproduce; if/when this gets deployed for real, expect 30-50% lower per-host.

**The `mlflow-tracking` chart vs the `mlflow` k8s manifest**: both exist. The chart is for env-templated deploys. The static manifest in `platform/k8s/mlflow/` is for the bootstrap (chicken-and-egg: you can't deploy MLflow via Helm if your CI/CD wants MLflow to be deployed already). Should consolidate eventually.

**Things to test if/when I actually deploy this**:
- KServe canary rollback webhook actually fires on metric breach (mentioned in `blue-green-deploys.md`, untested)
- OPA Gatekeeper constraints actually reject what they should
- Workload Identity bindings between SAs and AAD apps actually work
- DR runbook step 1 (Postgres geo-failover via CLI) — the documented `az` command may have changed
