# Contributing

This is a reference architecture repository. Most contributions will be to
the documentation, ADRs, or example service skeletons.

## Pull requests

- **Each PR has one purpose.** A documentation change is not bundled with a
  Terraform change. Reviewers should be able to evaluate one thing at a time.
- **ADRs are append-only.** Don't edit accepted ADRs. If a decision needs to
  change, write a new ADR that supersedes the old one and update the index.
- **Runbooks are living docs.** Edits are welcome — incidents teach us
  things, and the runbook should reflect what we've learned.

## ADR format

See `docs/architecture/adr/0000-index.md` for the template. The "Revisit if"
section is required.

## Local development

```bash
# Run a service's tests
cd services/<service-name>
pip install -e ".[dev]"
pytest

# Validate Terraform
cd infra/terraform/envs/dev
terraform init -backend=false
terraform validate

# Render a Helm chart
helm template charts/<chart-name>

# Check OPA constraints render
kubectl apply --dry-run=client -f platform/security/opa-gatekeeper/
```

## Style

- Python: ruff, mypy. See `pyproject.toml` per service.
- Terraform: `terraform fmt -recursive`, tflint.
- YAML: 2-space indent, no tabs.
- Markdown: prose, not bullet-points-everywhere. ATX-style headers.

## Commit messages

Conventional commits (`feat:`, `fix:`, `docs:`, `chore:`, etc.) — not enforced
by tooling, just convention. Reference the ADR or runbook the change relates to
where applicable.
