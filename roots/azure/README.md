# roots/azure

Thin root for Azure lab/prod deployments.

```bash
az login
az account set --subscription <subscription-id>

cd roots/azure
tofu init
tofu plan  -var-file=../../examples/azure-lab-single-site/terraform.tfvars.json
tofu apply -var-file=../../examples/azure-lab-single-site/terraform.tfvars.json
```

Auth via Azure CLI or `ARM_*` environment variables — never in tfvars.
See `docs/operators/azure.md`.
