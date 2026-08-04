# roots/aws — thin composition root

Declares the AWS provider (credentials via env/identity), then:

1. `modules/core` → `resolved`
2. `modules/providers/aws` → `provisioned`
3. `modules/core/manifest` → `manifest.json` / `inventory.ini` / `report.md`

No resource logic here. Local state only (V1 / DR-11).

## Usage

```bash
cd roots/aws
tofu init
tofu plan -var-file=../../examples/aws-lab-single-site/terraform.tfvars.json
# apply when ready (requires real AMIs + AWS credentials):
# tofu apply -var-file=../../examples/aws-lab-single-site/terraform.tfvars.json
```

See `examples/aws-lab-single-site/README.md`.
