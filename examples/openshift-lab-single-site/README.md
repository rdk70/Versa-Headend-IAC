# Example: OpenShift / KubeVirt lab-single-site

Requires OpenShift with **KubeVirt + CDI** (and Multus for extra NICs).

```powershell
$env:KUBECONFIG="C:\path\to\kubeconfig"
cd roots/openshift
tofu init
tofu plan -var-file=../../examples/openshift-lab-single-site/terraform.tfvars.json
```

`images.*.identifier` = containerDisk image ref, or `https://…qcow2` for CDI DataVolume import.
