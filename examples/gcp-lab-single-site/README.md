# Example: GCP lab-single-site (release 23.1)

Same profile as AWS/Azure (`lab-single-site` v1.1.0 including VMS).

## Auth

```bash
gcloud auth application-default login
gcloud config set project YOUR_GCP_PROJECT_ID
```

Set `admin_boundary_ref` to the project ID. Credentials never go in this file.

## Images

`images.*.format` must be `image`. `identifier` is a GCP image self-link / name
from `versa-image-prep` (must exist in the project or be shared).

## Plan / apply

```powershell
cd roots/gcp
tofu init
tofu plan  -var-file=../../examples/gcp-lab-single-site/terraform.tfvars.json
tofu apply -var-file=../../examples/gcp-lab-single-site/terraform.tfvars.json
```

Handoff lands under `out/hq-gcp-lab/`.
