# TODO

Things to get to.

## P1 — would be embarrassing not to have

- [ ] Streaming materializer service skeleton (referenced in deployment-view, doesn't exist yet)
- [ ] MLflow auth proxy sidecar (referenced in ADR-004, doesn't exist)
- [ ] Wire up Cosign signature verification in KServe admission (currently OPA enforces "from ACR", not signature)

## P2 — would improve the artifact

- [ ] Diagram: actually draw out the data flow in mermaid or similar. ASCII in `data-flow.md` is OK but a real diagram would help.
- [ ] Per-environment Helm values files (charts have base values.yaml; need values-dev.yaml etc.)
- [ ] Architecture diagrams in `docs/architecture/diagrams/` are an empty directory right now
- [ ] Drift incident postmortem to balance the two ML-side ones

## P3 — nice to have

- [ ] Argo CD app-of-apps manifests in `platform/k8s/bootstrap/`
- [ ] Reproduce.sh in training-orchestrator (referenced in training-pipeline.md)
- [ ] Sample notebook to demonstrate training reproducibility from MLflow run ID
- [ ] Feature engineering example (currently just referenced, no real code)

## Known gaps I'm OK with for now

- Service skeletons are skeletons. This is a reference architecture, not a deployed app.
- Terraform hasn't been applied against a real Azure subscription. Validated, not applied.
- No CI artifacts (test reports, coverage badges, etc.) because there's no real CI history yet
- Datadog dashboards are JSON exports as code; not deployed anywhere

## Done (sanity check on my own progress)

- Architecture docs, ADRs, runbooks, postmortems
- Terraform modules and env compositions  
- Helm charts (7)
- Service skeletons (6)
- GitHub Actions pipelines
- OPA Gatekeeper constraints
- Datadog config (monitors, SLOs, dashboards, synthetic)
- Contracts (OpenAPI + event schemas)
