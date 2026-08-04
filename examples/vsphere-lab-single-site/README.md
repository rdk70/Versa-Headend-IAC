# Example: vSphere lab-single-site

Requires **vCenter + ESXi**. Templates named in `images.*.identifier` must exist.

```powershell
$env:VSPHERE_SERVER="vcenter.lab.example"
$env:VSPHERE_USER="administrator@vsphere.local"
$env:VSPHERE_PASSWORD="***"   # never commit
cd roots/vsphere
tofu init
tofu plan -var-file=../../examples/vsphere-lab-single-site/terraform.tfvars.json
```
