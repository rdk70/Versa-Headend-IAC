# modules/providers/gcp

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Provider: `hashicorp/google`
- Images: GCP image self-link / family / name (`format: image`) from `versa-image-prep`
- Auth: ADC (`gcloud auth application-default login`) or `GOOGLE_APPLICATION_CREDENTIALS`
- Networks: VPC + subnets (create) or existing subnet self-links
- Public: per-node external IP (`direct_ip`); no LB in V1
- Inter-site: Interconnect must pre-exist
