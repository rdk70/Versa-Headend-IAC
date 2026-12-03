# Handoff to the Versa Ansible project

This file is the brief for the separate Ansible project that configures Versa application software. The OpenTofu repo (`versa-headend-iac`) only builds virtual machines, networks, and security rules, then writes a manifest. It does not form clusters, install certificates, rotate passwords, or enable Secure Mode.

Read the manifest for a given apply. Do not inspect AWS to decide what exists. If `out/<deployment>/manifest.json` is missing, that deployment has not been handed off yet.

## What you are given

After a successful apply, the repo root contains `out/<deployment_name>/`:

| File | What it is |
|---|---|
| `manifest.json` | The contract. `schema_version` **1.2**. JSON Schema `schemas/manifest.schema.json` in this repo (Draft 2020-12). Do not validate it with the schema from Git tag `v1.0.0`: that schema has no `networks`, no `sase_gateway`, no `vms_personality`, and no `secondary_ips`. |
| `manifest.yaml` | The same object as YAML. |
| `inventory.ini` | Ansible inventory generated from the manifest. `ansible_user=admin`. |
| `report.md` | Human review. No secrets. |

`manifest.json` is the source of truth when the files disagree.

The first deployment you will receive is named **`hq-ha-lab`**. Its files will be `out/hq-ha-lab/`. It is profile **`prod-ha-single-site` version 1.1.0** on AWS, release family **23.1**, `fips_mode: true`, one logical site named `primary`. The account in the deployment file is `920814761460`, region `us-east-1`, zone `us-east-1a`. Every node is in that one zone. Spreading nodes across zones is not implemented.

An older apply of this same name may still be in AWS with different hostnames and a smaller set of nodes. Ignore it. Wait until this code has been applied and `out/hq-ha-lab/manifest.json` lists the nodes in the table below.

## What you configure

Configure the whole footprint. Terraform will not do any of this.

- Director 23.1 cluster: primary, secondary, and arbiter. On 23.1 that is the container cluster (primary / secondary / arbiter), not a 22.1 active/standby pair. Release 22.1 is out of scope.
- Concerto 13.1 cluster: primary, secondary, and arbiter.
- Analytics cluster: one node with personality `analytics`, one with personality `search`.
- Controller pair. Both nodes use the same VOS image. They are an active/active pair. Application pairing is yours.
- Service VNF pair. Same VOS image as the Controllers. No LAN interface.
- VMS 5.3: one control node and two workers. Bring up Kubernetes. Three nodes is the HA minimum. The VMS elastic IP is `interfaces[].secondary_ips` where `purpose` is `vms_elastic`, on `vms-control-pri-1` `eth1` (CTRL), `10.21.1.254` in hq-ha-lab. It is attached as a secondary private IP on that ENI. It cannot change after VMS is configured. VRRP will not move it on a cloud. Do not configure VRRP, keepalived, or a cloud API to move it.
- One SASE Gateway. It is a single node. It has no primary or secondary.
- Addresses on every interface except the one the guest already learned from the hypervisor. See "Interfaces inside the guest".
- TLS certificates for every public HTTPS endpoint.
- Bootstrap password rotation on first contact. See "Credentials".
- Secure Mode / FIPS enablement inside the product. `fips_mode: true` means the Director, Analytics, and Concerto images were selected as FIPS builds. It does not mean the product is in Secure Mode.

DNS, load balancers, and remote Terraform state are out of scope on both sides of this handoff. Public HTTPS is one public IP per node on port 443 (`direct_ip`).

## What you must not do

- Do not put bootstrap passwords, API keys, or private keys in git, inventory, the manifest, or logs.
- Do not change instance names, private addresses, or security groups in AWS. Those belong to this repo. If a port you need is closed, send that back here.
- Do not treat image choice as proof of FIPS, STIG, or Secure Mode compliance.
- Do not configure a 22.1 Director HA pair. Supported versions are release **23.1**, Concerto **13.1**, and VMS **5.3**.

## How you reach the nodes

`ansible_access` in the manifest is the path:

`runner -> primary_director -> other_components`

The jump host is the primary Director.

- When the profile has a Director with cluster role `primary`, that node is the jump host. In this deployment that is `dir-pri-1`.
- When the only Director is cluster role `standalone`, that node is the primary. The lab profile is that case. Use it as the jump host.

`ansible_access.primary_director` is that node id. `primary_director_mgmt_address` is its management address. `components_reachable_only_via_primary_director` lists every other node.

SSH listen user is `admin` on every component. Terraform does not install an SSH key.

The runner source in this deployment file is `10.99.0.0/24` (`ansible_runner_cidrs`). AWS allows TCP 22 from that CIDR only to the Director security groups (`director` and `director_arbiter`). Public SSH is off. From a Director, AWS allows all TCP to every other component security group in the VPC, so the jump host can reach the other guests on their private addresses. The runner cannot SSH straight to a Controller, VMS node, or Gateway.

ICMP from inside the VPC is allowed on management and control interfaces. It is not allowed on WAN interfaces.

## Credentials

Username is `admin` for every component.

Terraform never stores or prints the password. Read `docs/security/bootstrap-credentials.md` in this repo for the factory defaults and put them in Ansible Vault (or the CI secret store), keyed by component. Concerto 13.1 uses a different factory password than Director, Analytics, VOS, and VMS. Rotate every password on first contact. Do not copy the defaults into this handoff, into playbooks, or into group_vars that get committed.

## Images on this deployment

The manifest records the image that was actually used. These are the versions in the current deployment file. Service VNFs and the SASE Gateway use the Controller image. The Director arbiter uses the Director image. The Concerto arbiter uses the Concerto image.

| Role | Version | FIPS flag |
|---|---|---|
| Director, Analytics | 23.1.2 | true |
| Controller, Service VNF, SASE Gateway | 23.1.2 VOS | true on the image record; VOS is not name-checked |
| Concerto | 13.1.1 | true |
| VMS | 5.3.1 | true; VMS is always treated as FIPS |

Build strings in that file still say `placeholder`. Trust `version` and the AMI id in the manifest, not the build string, until those strings are filled in.

## Clusters and names

There is one logical site, `primary`. The words primary and secondary in a node id are cluster roles inside that site, not a second site.

Instance name in AWS is `hq-ha-lab-<id>`. Ranks in the id are `pri`, `sec`, `ter`, `quad`, `quin`, and `arb`. A repeated Controller or Service VNF takes the rank from its position. VMS peers that share a personality stay `pri` and count. The SASE Gateway is `sase-1`.

| Id | Cluster | Role you configure |
|---|---|---|
| `dir-pri-1` | `dir-cluster-1` | Director primary. Jump host. |
| `dir-sec-1` | `dir-cluster-1` | Director secondary. |
| `dir-arb-1` | `dir-cluster-1` | Director arbiter. |
| `conc-pri-1` | `conc-cluster-1` | Concerto primary. |
| `conc-sec-1` | `conc-cluster-1` | Concerto secondary. |
| `conc-arb-1` | `conc-cluster-1` | Concerto arbiter. |
| `ana-analytics-pri-1` | `ana-cluster-1` | Analytics personality `analytics`. |
| `ana-search-pri-1` | `ana-cluster-1` | Analytics personality `search`. |
| `vms-control-pri-1` | `vms-cluster-1` | VMS control node. |
| `vms-worker-pri-1` | `vms-cluster-1` | VMS worker. |
| `vms-worker-pri-2` | `vms-cluster-1` | VMS worker. |
| `svnf-pri-1` | `svnf-pair-1` | Service VNF. |
| `svnf-sec-1` | `svnf-pair-1` | Service VNF. |
| `ctrl-pri-1` | `ctrl-cluster-1` | Controller. |
| `ctrl-sec-1` | `ctrl-cluster-1` | Controller. |
| `sase-1` | `sase-gw-1` | SASE Gateway. Standalone. |

On each node in the manifest:

- `component_type` is the infrastructure type (`director_arbiter` and `concerto_arbiter` are their own types).
- `cluster.role` is `primary`, `secondary`, `arbiter`, `member`, or `standalone`.
- `arbiter` is true on the two arbiters.
- `analytics_personality` is set on Analytics nodes.
- `vms_personality` is `control` or `worker`.
- `ansible_host_vars.cluster_role` repeats `cluster.role`.
- `ansible_host_vars.versa_planned_mgmt_ip` is the management address you must end up with.

Inventory groups you can target:

| Group | Members |
|---|---|
| `directors` | All three Directors, including the arbiter. |
| `directors_primary` | `dir-pri-1` only. A lab standalone Director is also placed here. |
| `analytics` | Both Analytics nodes. |
| `analytics_search` | `ana-search-pri-1`. |
| `concerto` | All three Concerto nodes. There is no `concerto_primary` group. Select on `cluster_role`. |
| `vms` | All three VMS nodes. |
| `vms_control` | `vms-control-pri-1`. |
| `vms_worker` | Both workers. |
| `service_vnfs` | Both Service VNFs. |
| `controllers` | Both Controllers. |
| `sase_gateways` | `sase-1`. |
| `site_primary` | Every node. |

There is no secondary or arbiter inventory group. Use `cluster_role`.

## Networks

| Role | CIDR | Gateway | Who has a NIC here |
|---|---|---|---|
| MGMT | `10.21.0.0/24` | `10.21.0.1` | Every node |
| CTRL | `10.21.1.0/24` | `10.21.1.1` | Everyone except the SASE Gateway |
| WAN1 | `10.21.2.0/24` | `10.21.2.1` | Controllers, Service VNFs, SASE Gateway. Public subnet. |
| LAN1 | `10.21.3.0/24` | `10.21.3.1` | SASE Gateway only |

VPC CIDR is `10.21.0.0/16`.

The VMS elastic IP is `interfaces[].secondary_ips` where `purpose` is `vms_elastic`, on `vms-control-pri-1` `eth1` (CTRL), `10.21.1.254` in hq-ha-lab. It is attached as a secondary private IP on that ENI. It cannot change after VMS is configured. VRRP will not move it on a cloud.

Private addresses are assigned by rule, not by a table in the profile. On each subnet the hosts start at `.11`. Order is component, then rank, then node id:

1. Director (`pri`, then `sec`, then `arb`)
2. Concerto (same rank order)
3. Analytics (id order when the rank is equal)
4. VMS
5. Service VNF
6. Controller
7. SASE Gateway

Rank order is `pri`, `sec`, `ter`, `quad`, `quin`, then `arb`. The arbiter is last inside its component on purpose.

These are the addresses this deployment will write into the manifest. After apply, read them from `nodes[].interfaces[]`. Do not hardcode the table into a playbook.

| Id | MGMT | CTRL | WAN1 | LAN1 |
|---|---|---|---|---|
| `dir-pri-1` | `10.21.0.11` | `10.21.1.11` | | |
| `dir-sec-1` | `10.21.0.12` | `10.21.1.12` | | |
| `dir-arb-1` | `10.21.0.13` | `10.21.1.13` | | |
| `conc-pri-1` | `10.21.0.14` | `10.21.1.14` | | |
| `conc-sec-1` | `10.21.0.15` | `10.21.1.15` | | |
| `conc-arb-1` | `10.21.0.16` | `10.21.1.16` | | |
| `ana-analytics-pri-1` | `10.21.0.17` | `10.21.1.17` | | |
| `ana-search-pri-1` | `10.21.0.18` | `10.21.1.18` | | |
| `vms-control-pri-1` | `10.21.0.19` | `10.21.1.19` | | |
| `vms-worker-pri-1` | `10.21.0.20` | `10.21.1.20` | | |
| `vms-worker-pri-2` | `10.21.0.21` | `10.21.1.21` | | |
| `svnf-pri-1` | `10.21.0.22` | `10.21.1.22` | `10.21.2.11` | |
| `svnf-sec-1` | `10.21.0.23` | `10.21.1.23` | `10.21.2.12` | |
| `ctrl-pri-1` | `10.21.0.24` | `10.21.1.24` | `10.21.2.13` | |
| `ctrl-sec-1` | `10.21.0.25` | `10.21.1.25` | `10.21.2.14` | |
| `sase-1` | `10.21.0.26` | | `10.21.2.15` | `10.21.3.11` |

Public IPv4 addresses do not exist until apply. They are on `interfaces[].public_ip`. HTTPS 443 is published on the management NIC of every Director (including the arbiter) and every Concerto node (including the arbiter). Analytics has no public address. Each Controller and the SASE Gateway WAN NIC gets its own public address so branches can reach it. Service VNF WAN stays private.

`networks[]` on the manifest has `cidr`, `prefix_length`, and `gateway` for each role. Use that instead of typing the prefix into inventory.

`interfaces[].pos` is the device index. `interfaces[].mac_address` is the hypervisor MAC, filled in after apply.

## Interfaces inside the guest

You configure every interface the guest did not bring up on its own. The management NIC is device index 0. AWS DHCP on that NIC usually already has the manifest address. Control, WAN, and LAN are present at boot (they are attached by the launch template) and still need the address from the manifest. Use `interfaces[].private_ip` for that `role`. Do not pick a new subnet address.

`interfaces[].name` is the Versa name. `interfaces[].pos` is the AWS device index. The guest names NICs `eth0`, `eth1`, `eth2` in the order they appear, because these images use classic `eth` names.

| Component | pos | Manifest name | Role |
|---|---|---|---|
| Director, Analytics, Concerto, VMS | 0 | `eth0` | MGMT |
| Director, Analytics, Concerto, VMS | 1 | `eth1` | CTRL |
| Controller, Service VNF | 0 | `eth0` | MGMT |
| Controller, Service VNF | 1 | `vni-0/0` | CTRL |
| Controller, Service VNF | 2 | `vni-0/1` | WAN1 |
| SASE Gateway | 0 | `eth0` | MGMT |
| SASE Gateway | 1 | `vni-0/0` | WAN1 |
| SASE Gateway | 3 | `vni-0/1` | LAN1 |

The SASE Gateway has no device index 2. The LAN NIC is the third NIC the guest sees, so the kernel calls it `eth2`, while the manifest calls it `vni-0/1` at pos 3. Bind it by device index or MAC, not by assuming the kernel name equals the manifest name.

Director has no third (DMZ) NIC. VMS has no third NIC. Service VNF has no LAN.

## What AWS already allows

All TCP between component security groups inside the VPC. All egress. TCP 443 from the internet to Director, Director arbiter, Concerto, and Concerto arbiter. TCP 22 from `ansible_runner_cidrs` to Directors only.

UDP 4790, UDP 500, and UDP 4500 from the internet are open on the **Controller** security group only. They are not open on the Service VNF or SASE Gateway security groups. The SASE Gateway has a public WAN address. The Service VNF does not. If branch traffic must hit the SASE Gateway on those ports, that change belongs in this repo, not in a playbook.

## Fields that matter on each manifest node

- `id`, `hostname`, `instance_id`
- `component_type`, `component_role`, `cluster`, `arbiter`
- `analytics_personality`, `vms_personality`
- `mgmt_address`
- `interfaces[]`: `name`, `role`, `private_ip`, `public_ip`, `secondary_ips`
- `image.version`, `image.identifier`, `image.fips`
- `ansible_groups`, `ansible_host_vars`

`dependency_order` is the address-sort bucket (Director 10, Concerto 20, Analytics 30, VMS 40, Service VNF 50, Controller 60, SASE 70). It is not a play order you have to follow, except that the jump host has to accept SSH before anyone else can be reached.

## Practical order inside the project

The project owns all of the components. Reachability still has an order:

1. Confirm `dir-pri-1` accepts SSH as `admin` and rotate that password.
2. Configure `eth1` on the three Directors, then form the Director cluster with `dir-pri-1`, `dir-sec-1`, and `dir-arb-1`.
3. From that jump host, bring up the other guests' extra interfaces and rotate their passwords.
4. Form Concerto, Analytics, VMS, the Controller pair, the Service VNF pair, and the SASE Gateway. Attach certificates to the public 443 listeners.

If a manifest field you need is missing, add it on this side. Do not scrape the cloud account to fill the gap.
