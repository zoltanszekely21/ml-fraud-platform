# Argo Workflows install notes

Argo Workflows is installed via Helm at platform bootstrap. The controller
runs in the `argo` namespace, and workflows execute in `ml-batch`.

Key configuration:
- `workflowDefaults.spec.serviceAccountName: training-orchestrator`
- `workflowDefaults.spec.activeDeadlineSeconds: 21600` (6h max)
- `workflowDefaults.spec.ttlStrategy.secondsAfterCompletion: 604800` (7d retention)
- Persistence: workflow archive in Postgres (`mlflow` instance, `argo_archive` db)

Install via:
```
helm install argo-workflows argo/argo-workflows \
  --namespace argo \
  --values platform/k8s/argo-workflows/helm-values.yaml
```
