# AWS `prod-ha-single-site` example (plan-only)

Example input for profile **`prod-ha-single-site`** on `roots/aws`. Intended for
**`tofu plan`** / schema validation — **not** applied in CI or by default in labs.

- Replace placeholder `ami-0000000000000000x` values with real AMIs from your account.
- Credentials via environment / instance profile only — **no secrets** in this file.
- Application HA/cluster formation remains **Ansible**; this root provisions infra only.

```powershell
cd roots/aws
tofu init
tofu plan -var-file=../../examples/aws-prod-ha-single-site/terraform.tfvars.json
```
