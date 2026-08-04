#!/usr/bin/env python3
"""Validate every JSON Schema in this repo against Draft 2020-12.

Usage (from anywhere):  python3 tools/validate_schemas.py
Requires:               pip install jsonschema
"""
import glob
import json
import os
import sys

try:
    from jsonschema import Draft202012Validator
except ImportError:
    sys.exit("Missing dependency: pip install jsonschema  (Draft 2020-12 validator required)")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
patterns = [os.path.join(ROOT, "schemas", "*.json"),
            os.path.join(ROOT, "profiles", "schema", "*.json")]
files = sorted(p for pat in patterns for p in glob.glob(pat))

if not files:
    sys.exit("No schema files found under schemas/ or profiles/schema/.")

ok = True
for path in files:
    rel = os.path.relpath(path, ROOT)
    try:
        with open(path) as fh:
            schema = json.load(fh)          # proves valid JSON
        Draft202012Validator.check_schema(schema)  # proves valid Draft 2020-12
        print(f"OK    {rel}")
    except Exception as exc:                 # noqa: BLE001
        ok = False
        print(f"FAIL  {rel}: {exc}")

print("\nAll schemas valid." if ok else "\nSCHEMA VALIDATION FAILED.")
sys.exit(0 if ok else 1)
