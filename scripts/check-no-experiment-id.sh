#!/usr/bin/env bash
# pre-commit hook: catch hardcoded MLflow experiment IDs.
# Burned me once. Never again.
set -e
if grep -rEn 'experiment_id\s*=\s*["\047][0-9]+["\047]' "$@"; then
  echo "ERROR: hardcoded MLflow experiment_id detected"
  echo "Use the env-specific config or look up by name"
  exit 1
fi
