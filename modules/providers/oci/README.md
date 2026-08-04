# modules/providers/oci

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Provider: `oracle/oci`
- Images: OCI image OCID (`format: image`) from `versa-image-prep`
- Auth: `~/.oci/config` or `OCI_TENANCY_OCID` / `OCI_USER_OCID` / key env (never in tfvars)
- Networks: VCN + subnets (create) or existing subnet OCIDs
- Public: per-node public IP (`direct_ip`); no LB in V1
- Inter-site: FastConnect must pre-exist
