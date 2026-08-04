# Example: Nutanix AHV lab-single-site

```powershell
$env:NUTANIX_USERNAME="admin"
$env:NUTANIX_PASSWORD="***"
cd roots/nutanix
tofu init
tofu plan -var-file=../../examples/nutanix-lab-single-site/terraform.tfvars.json
```

Set `nutanix_endpoint`, cluster UUID, and Prism image names/UUIDs before apply.
