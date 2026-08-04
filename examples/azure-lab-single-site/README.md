# Example: Azure lab-single-site (release 23.1)

Same profile as AWS/Proxmox (`lab-single-site` v1.1.0 including VMS).

## Auth

```bash
az login
az account set --subscription <your-subscription-id>
```

Update `admin_boundary_ref` to that subscription GUID. Credentials never go in this file.

## Images

Replace placeholder gallery/image resource IDs under `images.*.identifier` with
real managed image or Shared Image Gallery version IDs from `versa-image-prep`
(`format: vhd`).

## Plan / apply

```powershell
cd roots/azure
tofu init
tofu plan  -var-file=../../examples/azure-lab-single-site/terraform.tfvars.json
tofu apply -var-file=../../examples/azure-lab-single-site/terraform.tfvars.json
```

Handoff lands under `out/hq-azure-lab/`.
