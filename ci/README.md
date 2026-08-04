# CI pipelines (Phase 6)

Cloud-hosted runners are optional. These scripts are the **source of truth** for
what CI must run (architecture §12 / Q‑D5). GitHub Actions wraps them in
`.github/workflows/ci.yml`.

## Jobs

| Job | Script | Purpose |
|---|---|---|
| schema | `ci/pipelines/schema.sh` | JSON Schema + fixture validation |
| fmt-validate | `ci/pipelines/fmt-validate.sh` | `tofu fmt -check` + `tofu validate` on roots |
| policy | `ci/pipelines/policy.sh` | Conftest on a saved plan JSON |

## Local

```powershell
# From repo root
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

## Policy (Conftest)

```bash
# Plan gate (after plan)
tofu plan -out=plan.out && tofu show -json plan.out > plan.json
conftest test -p ci/policy plan.json

# Fixture smoke (no cloud)
conftest test -p ci/policy ci/policy/testdata/plan_ok.json
# plan_deny_lb.json must FAIL
```

Policies: no LBs, no bootstrap password strings in planned attrs, no `0.0.0.0/0`
SSH on AWS SG rules. HCL check (`tf_files.rego`): no `terraform.backend` blocks.

## Installing Conftest

Conftest is **not** vendored in this repo. Install the CLI locally:

- **Windows:** `scoop install conftest` or `choco install conftest`, or download from [releases](https://github.com/open-policy-agent/conftest/releases)
- **macOS:** `brew install conftest`
- **Linux / CI:** see `.github/workflows/ci.yml` (pinned **v0.56.0** tarball)

Docs: https://www.conftest.dev/install/
