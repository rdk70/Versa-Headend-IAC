# Example: AWS lab-single-site (release 23.1)

End-to-end example for Phase 4. Creates a VPC + MGMT/CTRL/WAN1 subnets and four
nodes: Director, Analytics (standalone), Controller, Concerto.

## AWS credentials (env / SSO) — not in this repo

There is **no** credentials file in git. The AWS provider uses your machine’s
normal AWS credential chain. Pick one:

### Option A — AWS IAM Identity Center (SSO)

```powershell
# One-time: configure an SSO profile (follow prompts)
aws configure sso

# Each session: log in (opens browser)
aws sso login --profile YOUR_PROFILE_NAME

# Point OpenTofu at that profile for this shell:
$env:AWS_PROFILE = "YOUR_PROFILE_NAME"
$env:AWS_DEFAULT_REGION = "us-west-1"
```

Or pass the profile on the plan/apply line (no secrets in tfvars):

```powershell
tofu plan `
  -var-file=../../examples/aws-lab-single-site/terraform.tfvars.json `
  -var="aws_profile=YOUR_PROFILE_NAME"
```

### Option B — Access keys in the environment

```powershell
$env:AWS_ACCESS_KEY_ID = "..."
$env:AWS_SECRET_ACCESS_KEY = "..."
$env:AWS_SESSION_TOKEN = "..."   # if using temporary creds
$env:AWS_DEFAULT_REGION = "us-west-1"
```

Do **not** put keys in `terraform.tfvars.json`.

### Sanity check

```powershell
aws sts get-caller-identity
```

That should show the account you expect (and match `admin_boundary_ref` in the tfvars).

## Images

AMI IDs live in `terraform.tfvars.json` under `images.*.identifier`.

## Plan / validate

```powershell
cd roots/aws
tofu init
tofu validate
tofu plan -var-file=../../examples/aws-lab-single-site/terraform.tfvars.json
```

Offline (no AWS):

```powershell
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

## Outputs after apply

Written under `out/<deployment_name>/`:

- `manifest.json` — Ansible handoff (no secrets)
- `inventory.ini` — Ansible inventory (`ansible_user=admin`)
- `report.md` — human review report

Bootstrap password is **never** in these artifacts; Ansible supplies it out-of-band.
