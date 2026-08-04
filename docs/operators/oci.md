# Operator guide — OCI

## What this root does

`roots/oci` provisions `lab-single-site` (or other profiles) in an OCI
compartment, then writes Ansible handoff under `out/`.

## Connection & secrets

| Item | Where |
|---|---|
| Tenancy | `admin_boundary_ref` (tenancy OCID) |
| Compartment | `oci_compartment_id` (root-only) |
| Auth | `~/.oci/config` or `OCI_*` env vars |
| Region / AD | `site_mapping.primary.region`; `.zone` = AD name or `1`/`2`/`3` |
| VCN CIDR | `vcn_cidr` (root-only) |

**Never** put API keys in tfvars.

## Networks

- `ownership: create` — VCN + subnets + IGW route table
- `ownership: use_existing` — `existing_ref` = subnet OCID

Public HTTPS nodes get `assign_public_ip` on the primary VNIC (`direct_ip`).
No load balancers in V1.

## Images

`images.*.format` must be `image`. Identifier is an OCI image OCID.

## Security / DCI

NSGs per component type. FastConnect must pre-exist
(`capabilities.intersite.must_preexist`).
