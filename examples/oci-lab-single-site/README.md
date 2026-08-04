# Example: OCI lab-single-site (release 23.1)

Same profile as AWS/Azure (`lab-single-site` v1.1.0 including VMS).

## Auth

Configure `~/.oci/config` or set `OCI_TENANCY_OCID`, `OCI_USER_OCID`,
`OCI_FINGERPRINT`, `OCI_PRIVATE_KEY_PATH`, `OCI_REGION`. Never put keys in tfvars.

Set:
- `admin_boundary_ref` = tenancy OCID
- `oci_compartment_id` = compartment OCID for resources

## Images

`images.*.format` must be `image`. `identifier` is an OCI image OCID from
`versa-image-prep`.

## Plan / apply

```powershell
cd roots/oci
tofu init
tofu plan  -var-file=../../examples/oci-lab-single-site/terraform.tfvars.json
tofu apply -var-file=../../examples/oci-lab-single-site/terraform.tfvars.json
```

Handoff lands under `out/hq-oci-lab/`.
