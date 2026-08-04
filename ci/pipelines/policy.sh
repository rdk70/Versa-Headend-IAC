#!/usr/bin/env bash
# Conftest policy gate on a Terraform/OpenTofu plan JSON.
# Usage: ci/pipelines/policy.sh path/to/plan.json
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PLAN_JSON="${1:-}"

if [[ -z "$PLAN_JSON" ]]; then
  echo "usage: $0 <plan.json>" >&2
  echo "create with: tofu plan -out=plan.out && tofu show -json plan.out > plan.json" >&2
  exit 2
fi

if ! command -v conftest >/dev/null 2>&1; then
  echo "ERROR: conftest not installed (https://www.conftest.dev/)" >&2
  exit 1
fi

conftest test -p "$ROOT/ci/policy" "$PLAN_JSON"
echo "OK policy pipeline"
