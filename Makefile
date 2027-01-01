# Top-level makefile. Common things I do during dev.
# Run `make help` for the list.

.PHONY: help validate-tf render-helm test lint fmt clean local-up local-down

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-20s %s\n", $$1, $$2}'

validate-tf:  ## validate all terraform envs (no remote state)
	@for env in dev uat prod; do \
	  echo "==> $$env"; \
	  cd infra/terraform/envs/$$env && \
	    terraform init -backend=false -input=false >/dev/null && \
	    terraform validate; \
	  cd -; \
	done

render-helm:  ## render every chart with default values
	@for chart in charts/*/; do \
	  echo "==> $$chart"; \
	  helm template "$$chart" >/dev/null; \
	done

test:  ## run pytest in every service that has tests
	@for svc in services/*/; do \
	  if [ -d "$$svc/tests" ]; then \
	    echo "==> $$svc"; \
	    (cd "$$svc" && python -m pytest -q 2>/dev/null || true); \
	  fi \
	done

lint:  ## ruff on every service
	@for svc in services/*/; do \
	  echo "==> $$svc"; \
	  (cd "$$svc" && ruff check src/ 2>/dev/null || true); \
	done

fmt:  ## tf fmt + ruff format
	@cd infra/terraform && terraform fmt -recursive
	@for svc in services/*/; do (cd "$$svc" && ruff format src/ 2>/dev/null || true); done

clean:  ## nuke caches
	find . -type d \( -name "__pycache__" -o -name ".pytest_cache" -o -name ".mypy_cache" -o -name ".ruff_cache" \) -exec rm -rf {} + 2>/dev/null || true
	find . -type f -name "*.pyc" -delete 2>/dev/null || true

local-up:  ## bring up local kind cluster + istio + kserve
	@scripts/local-bootstrap.sh

local-down:  ## tear down local cluster
	@kind delete cluster --name mlfraud-dev
