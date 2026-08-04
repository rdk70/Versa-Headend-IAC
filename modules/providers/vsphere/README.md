# modules/providers/vsphere

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Provider: `hashicorp/vsphere`
- Images: OVA/OVF template name or content-library item (`format: ova|ovf|iso`)
- Auth: `VSPHERE_USER` / `VSPHERE_PASSWORD` / `VSPHERE_SERVER` (never tfvars)
- Networks: create standard port group (lab) or `use_existing` port-group name
- NICs: VMXNET3 (S-02); interface order = pos (BR-04)
- Inter-site DCI must pre-exist
