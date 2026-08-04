#!/usr/bin/env bash
# Schema + fixture validation (no cloud credentials).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

python tools/validate_schemas.py
python tools/validate_fixtures.py

echo "OK schema pipeline"
