# Changelog

Notable changes by date. Not strictly semantic-versioned; this is a reference repo, version numbers don't mean much here.

## Unreleased

- Investigation agent: separating tool calls from agent loop for testability (PLAT-432, WIP)
- Drift monitor: catalogue of feature-specific PSI thresholds rather than the global default (PLAT-414, WIP)

## 2026-05

- Per-quantile calibration plots in model card generation (PLAT-308)
- Pinned Pydantic schema field-order in investigation-agent response_format (PLAT-401)
- LLM eval suite now gates dependabot PRs touching investigation-agent (PLAT-401)
- Cost monitor 2x baseline alert now pages (was ticket) — see 2026-04-22 PM

## 2026-04

- Real fix for retry storm from SDK upgrade (PLAT-401)
- Tokens-by-retry-count breakdown added to cost dashboard
- Threat model updated to reflect new prompt-injection mitigations

## 2026-03

- Score-distribution KS test added to offline champion/challenger gate (PLAT-308)
- Stratified calibration hold-out by score quantile
- Default canary window: 30min → 15min

## 2026-02

- ADRs 0001-0010 written
- Initial Terraform modules for AKS, networking, ACR, Postgres, Redis, Key Vault
- Argo Workflows training pipeline template
- KServe InferenceService for fraud-scorer
- MLflow self-hosted, Postgres backend, Blob artifact store

## 2026-01

- Initial repo, project structure, README outline
