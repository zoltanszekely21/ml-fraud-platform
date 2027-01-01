# 5. Argo Workflows for training orchestration

The training pipeline is a DAG of containerized steps: extract → engineer features → HPO → train → evaluate → register. Argo Workflows runs it.

Considered alternatives: Kubeflow Pipelines and Azure ML Pipelines.

## Argo over KFP

KFP is a thin layer over Argo with ML-specific UI. The install footprint is heavier (API server, MySQL/Postgres, MinIO, multiple deployments) for what's effectively a wrapper. The KFP v1→v2 migration was painful enough that I'm not sold on v2 stability yet, and even when KFP works, operators end up in Argo's UI because KFP's run view doesn't surface enough detail when things break.

If I were running a 50-data-scientist research org, KFP would justify itself. For a platform running one model family with a tight ops team, Argo is the right level of abstraction.

## Argo over Azure ML Pipelines

I'm not using Azure ML compute (AKS instead, see ADR-001). Using Azure ML Pipelines just to orchestrate Kubernetes jobs adds an indirection layer and ties the pipeline definition to Azure ML's API. Porting away would be a rewrite.

## What I actually like about Argo here

- Same controller and CLI I use in the sibling platforms. Operational consistency matters.
- The `WorkflowTemplate` resource factors out shared step definitions cleanly. Less verbose than it looks once you've written a few.
- Workload Identity integration is straightforward
- CRD-based, GitOps-friendly, no separate UI auth to wire up

## What I don't love

YAML verbosity. Mitigated with templates and (for ad-hoc runs) a small Python SDK wrapper. Not a deal-breaker.

## Revisit

If KFP v2 stabilizes meaningfully and offers concrete features we'd use that Argo doesn't natively do.

Related: ADR-004 (MLflow is where the runs are tracked).
