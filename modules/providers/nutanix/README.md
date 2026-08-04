# modules/providers/nutanix

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Provider: `nutanix/nutanix`
- Images: Prism image UUID/name (`format: qcow2|ova|image`) from `versa-image-prep`
- Auth: `NUTANIX_USERNAME` / `NUTANIX_PASSWORD` / endpoint (never tfvars)
- Networks: create VLAN subnet or `use_existing` subnet UUID
- Inter-site DCI must pre-exist
