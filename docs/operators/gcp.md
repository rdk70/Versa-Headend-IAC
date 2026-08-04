# Operator guide — GCP

## What this root does

`roots/gcp` provisions `lab-single-site` (or other profiles) in a GCP project,
then writes Ansible handoff under `out/`.

## Connection & secrets

| Item | Where |
|---|---|
| Project | `admin_boundary_ref` (project ID) |
| Auth | `gcloud auth application-default login` or `GOOGLE_APPLICATION_CREDENTIALS` |
| Region / zone | `site_mapping.primary.region`, `.zone` (e.g. `us-central1-a`) |
| VPC CIDR | `vpc_cidr` (root-only) |

**Never** put service account keys in tfvars.

## Networks

- `ownership: create` — VPC + subnets from `vpc_cidr` / per-role CIDRs
- `ownership: use_existing` — `existing_ref` = subnet self-link or name

Public MGMT endpoints get a reserved external IP (`direct_ip`). No load balancers.

## Images

`images.*.format` must be `image`. Identifier is a GCP image name/self-link.

## Security / DCI

Firewall rules by network tag (= component type). Interconnect must pre-exist
(`capabilities.intersite.must_preexist`).
