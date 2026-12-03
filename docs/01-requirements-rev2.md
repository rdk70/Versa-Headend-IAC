# Versa Networks Headend IaC — Phase 1 & 2 Deliverable (Revision 2)
### Research, Source Inventory, and Ratified Requirements Model (No code)

**Revision 2 supersedes Revision 1.** All Phase‑2 blocking questions (B1–B9) and the FIPS handling are now **ratified by the project owner** and folded in. Interface layouts for VOS roles are **confirmed**. This document is the single source of truth entering Phase 3 (architecture).

**Scope:** Phase 1 (research/source inventory) + Phase 2 (requirements/clarification). No Terraform/OpenTofu code, no finalized module hierarchy, no provider implementations. · **Date basis:** research conducted mid‑July 2026 against live `docs.versa-networks.com`; decisions ratified in review rounds 1–2.

---

## Status / confidence legend

| Tag | Meaning |
|---|---|
| ✅ **Confirmed** | Supported by authoritative Versa documentation retrieved during research. |
| 🟢 **Ratified** | Decided by the project owner in review (authoritative for this project regardless of doc state). |
| 🟡 **Confirmed w/ qualifications** | Supported, with release/scale/context caveats. |
| 🟠 **Open (minor)** | Small confirmation still outstanding; does **not** block Phase 3. |
| ⚪ **Not found (public)** | Not in public docs; may exist behind Versa's authenticated portal. |

> **Sourcing caveat (unchanged from Rev 1).** `docs.versa-networks.com` is publicly readable for the deployment/firewall/sizing articles used here, and several pages are current (sizing page modified **2026‑07‑02**; firewall page **2026‑05‑15**). Exact image filenames/checksums/marketplace IDs and some scale maxima live behind the authenticated portal. Where the owner ratified a value that public docs don't confirm, it is tagged 🟢 and treated as authoritative for this project.

---

## Ratified decision register (Phase‑2 close‑out)

The §16 "blocking questions" of Rev 1 are now closed. Their resolutions:

| ID | Decision | Detail |
|---|---|---|
| **DR‑1** (B1) 🟢 | Director cluster maxima | **23.1 only:** up to **4 members + 1 arbiter** (5 nodes). Release 22.1 is out of scope. |
| **DR‑2** (B2) 🟢 | Version compatibility | Supported versions are **23.1** (Director, Analytics, Controller/VOS), **Concerto 13.1**, and **VMS 5.3**. Versions are **recorded and passed to Ansible**. A DCA‑internal mismatch (Director/Analytics/Controller differ) is **advisory‑only**, never blocking. |
| **DR‑3** (B3) 🟢 | Images | **User supplies all image references** (ID/URI/name + format + checksum) per component; **no hardcoded IDs**. Warn on missing metadata. |
| **DR‑4** (B3/FIPS) 🟢 | FIPS naming rule | `fips` in the image **name** is required — consistently — **only for Director, Analytics, Concerto** (all three, or none). **VMS is always FIPS‑compliant** (no name check). **VOS (Controller / Hub Controller / Service VNF) uses one image for FIPS and non‑FIPS** (no name check). |
| **DR‑5** (B4) 🟢 | Provider scope | **All 9 environment types are Versa‑supported** (internal approval ahead of public docs). No "unsupported" labeling. |
| **DR‑6** (B4) 🟢 | Provider priority | **AWS → KVM → Proxmox → VMware vSphere** (fixed by brief), then recommended **Azure → GCP → OCI → Nutanix → OpenShift/KubeVirt**. (Amendment: proof-of-apply may deviate from this order when a lab is unavailable; scaffolds are still built in DR‑6 order. Live-proven so far: AWS, Proxmox, Azure — see docs/08-implementation-status.md.) |
| **DR‑7** (B5) 🟢 | VOS interface layouts | Confirmed (see §12). Layout is selected by **app role**, not image: ordinary Controller & Service VNF use `vni-0/0`=CTRL, `vni-0/1`=WAN1; Hub Controller uses `vni-0/0`=WAN1. |
| **DR‑8** (B6/FIPS) 🟢 | Bootstrap credential | **Username `admin` for all components.** Password default is **`versa123`** for Director/Analytics/VOS/VMS and Concerto **&lt; 13.1**. **Amendment:** Concerto **13.1+** ships default **`Versa@N3twork5sjc`**. Terraform does not inject or emit passwords; Ansible supplies them out‑of‑band and rotates immediately. See `docs/security/bootstrap-credentials.md`. (Amended by DR‑17 for Concerto 13.1+.) |
| **DR‑9** (B7/B8) 🟢 | Terraform/Ansible boundary + certs | HA/cluster formation, credential rotation, Secure‑Mode/FIPS enablement, and **all TLS certificates** → **Ansible**. Public‑endpoint publishing → Terraform. DNS → out of V1. |
| **DR‑10** (B8) 🟢 | Public endpoints | **Direct public IP per node** on 443 for Director and Concerto. Analytics has no public address. **No** LB, health check, WAF, DDoS, or rate‑limiting in V1 (documented as future options). Manifest keeps `publish_mechanism`. |
| **DR‑11** (B9) 🟢 | State | **Local state only** in V1; backend config kept local to the TF files. **No remote state backend.** (Overrides brief §29; remote state deferred to a future version.) |
| **DR‑12** 🟢 | VOS release | Interface layouts are for **23.1** only. Release 22.1 is out of scope. |
| **DR‑13** 🟢 | FIPS mechanism | **Explicit `fips_mode` flag** + name‑consistency validation (Director/Analytics/Concerto only). |
| **DR‑14** 🟢 | Service VNF interfaces | **No LAN** — Service VNF = `eth0` MGMT + `vni-0/0` CTRL + `vni-0/1` WAN1 (3 NICs), same as ordinary Controller. |
| **DR‑15** 🟢 | VMS HA minimum | **≥3 nodes** for HA (K8s quorum); 1 node for lab/standalone. |
| **DR‑16** 🟢 | Analytics scale model | Per site: **≤4 analytics + ≤2 search + ≤8 log‑forwarders** (=14). A deployment spans **primary + secondary** → **≤28 total**. "Standalone" = single all‑in‑one node (lab). |
| **DR‑17** 🟢 | Bootstrap exception (amends DR‑8) | Discovered during delivery: **Concerto 13.1+** default is `admin` / `Versa@N3twork5sjc` (not `versa123`). Director/Analytics/VOS/VMS and Concerto < 13.1 remain `admin`/`versa123`. All DR‑8 handling rules unchanged: passwords never in code/state/outputs/inventory/reports; supplied to Ansible out‑of‑band; rotated immediately. Detail: `docs/security/bootstrap-credentials.md`. |

**All Phase‑2 questions are now closed (DR‑1…DR‑16). Phase 1 & 2 are complete; no open items block Phase 3.**

---

## 1. Executive summary

This engagement builds an **OpenTofu‑primary (Terraform‑compatible)** IaC solution that **provisions** Versa headend infrastructure and performs **only minimal bootstrap** to make nodes reachable; a **separate Ansible** solution performs all Versa application configuration. Phase 1–2 is research + requirements only.

**Ratified baseline (what Phase 3 builds against):**

- **Components:** DCA complex (Director, Controller, Analytics) + Concerto + VMS. Controller/Hub Controller/Service VNF are **roles played by one VOS image**. ✅🟢
- **Director HA (23.1 only):** Docker/Gluster/Kafka cluster, primary/secondary/arbiter, up to 4 members + arbiter. Release 22.1 is out of scope. ✅🟢
- **Concerto** = primary/secondary/arbiter cluster, up to **9 nodes (4P+4S+1A)**; **Analytics** = analytics/search/log‑forwarder(+aggregator) cluster; both formed by **Ansible**. ✅
- **All 9 environments are in scope and Versa‑supported**, implemented in the order AWS → KVM → Proxmox → vSphere → Azure → GCP → OCI → Nutanix → OpenShift/KubeVirt. 🟢
- **Images are user‑supplied**; a **FIPS name‑consistency check** applies to Director/Analytics/Concerto only; **version mismatches are advisory, never blocking**. 🟢
- **Bootstrap** = `admin`/`versa123` password SSH for every component; **Ansible rotates immediately**. 🟢
- **Public 443** via **per‑node public IP** (no LBs in V1); **SSH default‑closed and allowlisted**; **local state only**. 🟢

**Net effect vs Rev 1:** every blocking question is closed, all flagged contradictions are resolved (see §5), and the requirements model is now internally consistent and ready for architecture. The most consequential technical facts remain the **release‑split Director HA** and the **role‑dependent VOS interface ordering** — both now confirmed and encoded in the matrices below.

**Recommended immediate path:** proceed to Phase 3 for **AWS first**, using the `lab-single-site` profile end‑to‑end, then expand per DR‑6.

---

## 2. Confirmed requirements (authoritative — from Versa docs)

Unchanged facts from Rev 1 that remain design‑stable:

**C‑1 Headend composition ✅** — Director + Analytics + Controller (DCA) + Concerto; VMS is an additional Kafka/Kubernetes messaging component. *(Headend Overview; Components; Concerto Overview.)*

**C‑2 Redundancy semantics ✅** — Director pair = active/standby; Controller pair = active/active; Analytics = analytics‑type + search‑type nodes, both active; four‑node Analytics cluster recommended. *(Headend Overview.)*

**C‑3 Placement guidance ✅** — redundant nodes in different fault domains; second DC/AZ for site redundancy; honor anti‑affinity. *(Headend Overview.)*

**C‑4 DCA version equality (doc) ✅ → superseded by DR‑2 as advisory** — Versa states all headend components should run the same version; per DR‑2 this is **not enforced as blocking** (recorded + advisory). *(Hardware & Software Requirements.)*

**C‑5 Concerto & VMS independent version tracks ✅** — Concerto (10.x/11.x) and VMS (5.1.1+) carry their own numbering. *(Software Requirements; VMS Install; Firewall Requirements.)*

**C‑6 Controller/Hub/Service‑VNF = VOS ✅🟢** — "A Versa Controller device is simply a VOS instance"; owner confirms all three are VOS roles from one image. *(Firewall Requirements; owner.)*

**C‑7 Director/Analytics interface convention ✅** — `eth0`=northbound(mgmt/REST/443), `eth1`=southbound(control); Director/Analytics route no data plane. *(Firewall Requirements.)*

**C‑8 Analytics cluster networking ✅** — intercluster DB/search/coordination (Cassandra 7000/7001/7199/9042/9160, Solr 8983, ZooKeeper 2181/2888/3888) on southbound; membership keyed to `eth1`. This is the "Replication" role. *(Firewall Requirements; Configure Analytics Cluster Nodes.)*

**C‑9 Director 23.1 container cluster ✅** — Swarm 2377, overlay 4789, GlusterFS 24007/49152:49200, Kafka 9092+i, PgSQL 5432, IPsec 500/4500 between nodes; primary/secondary/arbiter; per‑node WebSSH from 23.1.2. *(Firewall Requirements → Director 23.1+; Access the Versa CLI.)*

**C‑10 Director 22.1 two‑node HA — out of scope.** NCS 4566/4570 HA, including the 22.1.4 secure channel, is not supported. Director HA is the 23.1 container cluster in C‑9.

**C‑11 Concerto clustering ✅** — primary/secondary/arbiter; all‑primary (single AZ) or PSA (geo); 3‑node min, up to **9 (4P+4S+1A)**; image ISO or QCOW2; 2 NICs. *(Install Concerto; Firewall Requirements → Concerto.)*

**C‑12 VMS ✅** — Kafka/Kubernetes bus; control + worker nodes; images AMI/ISO/OVA/QCOW2; mgmt 8091, ingress 443, RADIUS 1813, MessageServer 1376/3101/3102, K8s control ports. *(Install VMS; Firewall Requirements → VMS.)*

**C‑13 Public 443 / restricted SSH is Versa's posture ✅** — Director/Concerto/Analytics expose 443; Versa hardening: open SSH 22 only to authorized IPs; restrict inter‑node ports to peer IPs. *(Firewall Requirements; Additional Security Hardening.)*

**C‑14 Director↔branch path ✅** — NETCONF/SSH 2022 + REST 8443 via Controller; REST‑API mesh 9182/9183; alarms 20514. *(Firewall Requirements; Troubleshoot Director↔Appliance.)*

**C‑15 Qualified platform baseline ✅ (extended by DR‑5)** — public docs qualify AWS/Azure/GCP/OCI/KVM/vSphere/Hyper‑V; per DR‑5 the owner confirms Proxmox/Nutanix/OpenShift are also approved. *(Hardware & Software Requirements; owner.)*

**C‑16 Default creds exist & must rotate ✅🟢** — VOS ships `admin`/`versa` defaults; cloud VOS must have passwords changed and eth0 public IP removed post‑onboard; `versa123` is the ratified bootstrap password (DR‑8). *(Firewall Requirements → Branch/Hub note; owner.)*

**C‑17 Secure Mode is an app‑layer config ✅** — "Enable Secure Mode" for Director; per DR‑9 it's Ansible's job; Terraform must only avoid violating it. *(Firewall Requirements → Enable Secure Mode.)*

**C‑18 Ordinary Controller vs Hub Controller interface ordering differs ✅🟢** — confirmed in §12; the IaC selects layout by **app role**. *(Owner.)*

---

## 3. User (brief) requirements — status after ratification

| # | Brief assumption (§) | Status | Resolution |
|---|---|---|---|
| V‑1/2/3 | Director 1–5; 23.1=4+arbiter | 🟢 | **Ratified (DR‑1):** 23.1 only → {1..4}+arbiter (≤5). 22.1 is out of scope. |
| V‑4 | Concerto 1–5 | 🟡→🟢 | Raise to **≤9 (4P+4S+1A)** per C‑11; profiles set concrete counts. |
| V‑5 | Analytics 1–28 | 🟢 | **Resolved (DR‑16):** per site ≤4 analytics + ≤2 search + ≤8 log‑forwarders (14); primary + secondary → **≤28 total**. The "28" is the two‑site maximum, not a per‑cluster cap. |
| V‑6 | Service VNF 1–3 | 🟢 | VOS role; interfaces confirmed (§12); count is profile‑level. |
| V‑7/9 | Controller/Hub 1–4 | 🟡 | Profile‑level bounds; product scales higher; hubs need **+8 control‑plane cores** ✅. |
| V‑8 | VMS 1–2 | 🟢 | **Resolved (DR‑15):** K8s control+worker; **≥3 nodes for HA**, 1 for lab. (Brief's "1–2" was a lab‑scale preliminary.) |
| V‑10 | Analytics personalities | 🟡 | analytics/search/log‑forwarder(+**aggregator**) ✅; "standalone" = single all‑in‑one node (naming minor‑open). |
| V‑11/12 | Controller/Hub interfaces | 🟢 | **Confirmed (DR‑7, §12).** |
| V‑13 | VMS image types | ✅ | AMI/QCOW2/OVA/ISO. |
| V‑14 | Network roles incl. Replication | 🟡 | Replication = Analytics southbound (eth1). ✅ |
| V‑15 | Public HTTPS/WAN model | 🟢 | Per‑node public IP (DR‑10). |
| V‑16 | Bootstrap admin/versa123 | 🟢 | **Ratified (DR‑8)** for all components/releases/FIPS. |

---

## 4. Source inventory (source register)

Unchanged from Rev 1 (all retrieved during research; dates are page `modified_time`).

| ID | Title | Modified | Applic. release | Used for |
|---|---|---|---|---|
| S‑01 | Headend Overview | 2025‑11‑05 | 20.2+ | Composition, redundancy, placement |
| S‑02 | Hardware & Software Requirements for Headend | **2026‑07‑02** | 20.2+/23.1.1+ | Sizing, NIC counts, platforms, VMS, version note |
| S‑03 | Firewall Requirements | **2026‑05‑15** | 23.1+ (22.1.4 and earlier out of scope) | Ports, Director HA, per‑component flows |
| S‑04 | Install Concerto | 2026‑06‑12 | current | Concerto cluster roles, 9‑node, images, NICs |
| S‑05 | Access the Versa CLI | 2026‑06‑15 | 23.1.1/.2 | Director P/S/arbiter nodes, WebSSH |
| S‑06 | Configure Analytics Cluster Nodes (Director UI) | 2026‑01‑05 | 23.1.1 | Analytics eth0/eth1, node types |
| S‑07 | Install & Configure VMS | 2025‑08‑14 | 5.1.1+ | VMS images, K8s, services |
| S‑08 | SD‑WAN Headend Design Guidelines | 2026‑04‑16 | current | Public‑Director DMZ 3rd interface |
| S‑09 | Install on KVM | 2025‑01‑14 | current | KVM qcow2, virtio/e1000, default creds |
| S‑10 | Consolidated SD‑WAN Design Guide | 2022‑08 | older than 23.1; cited for UDP 4790 only | UDP 4790, CGNAT range |
| S‑11 | Troubleshoot Director↔Appliance | 2025‑12‑05 | current | NETCONF 2022; `versa123` example |
| S‑13/14/16 | GitLab/GitHub example repos | 2019–2022 | older than 23.1 | **Reference only** (§6) |
| S‑15 | `terraform-provider-versadirector` | — | — | **App‑config; out of infra scope** (§6/DR‑9) |

**Still to be sourced (authenticated portal / release notes / SE):** exact image filenames + checksums + marketplace/gallery IDs (mitigated by DR‑3 user‑supplied); Analytics counting model; VMS min‑HA topology; and — where the owner wants belt‑and‑suspenders — written Versa confirmation of Proxmox/Nutanix/OpenShift qualification (per DR‑5 it's ratified regardless).

---

## 5. Contradictions and ambiguities — resolution status

| ID | Item | Status |
|---|---|---|
| D‑1 | Provider qualification vs brief list | ✅ **Resolved (DR‑5):** all 9 supported. |
| D‑2 | "Different versions" vs "same version" | ✅ **Resolved (DR‑2):** advisory‑only, never blocking. |
| D‑3 | Director 23.1 cluster max | ✅ **Resolved (DR‑1):** 4 + arbiter. |
| D‑4 | Concerto ceiling (brief 5 vs doc 9) | ✅ Adopt 9 (4P+4S+1A). |
| D‑5 | Analytics "28" / "standalone" / aggregator | ✅ **Resolved (DR‑16):** 28 = two‑site max (14/site: 4A+2S+8LF); "standalone" = single all‑in‑one node (lab); aggregator retained. |
| D‑6 | "Replication" as distinct role | ✅ = Analytics southbound (eth1). |
| D‑7 | Public Director DMZ 3rd interface | ✅ **Resolved:** with per‑node public IP + simplicity (DR‑10), V1 base Director = **2 NICs** (eth0 public‑443 + eth1 southbound); the **DMZ 3rd interface is an optional hardening pattern**, supported but not default. Owner may enable per profile. |
| D‑8 | Hub Controller indices | ✅ **Resolved (DR‑7).** |
| D‑9 | Bootstrap default per component | ✅ **Resolved (DR‑8):** uniform admin/versa123. |
| D‑10 | Engine/provider licensing & versions | 🟠 Deferred to Phase 3 (§17, Q‑D1) — brief forbids premature pinning. |

---

## 6. Potentially outdated examples

Unchanged: **all Versa example repos predate 23.1 and are reference‑only, never copied.** `terraform_automation` (2022), `devops /cf` + `/terraform`, `terraform-gcp-headend` (2021), and 16.1‑era lab guides all require re‑derivation against S‑02/S‑03. `terraform-provider-versadirector` is **app‑config** and out of the infra layer's scope (DR‑9). Project rule: **derive from current docs, not examples**, re‑checking each for age/release/provider‑version/security/limitations/maintenance (§2).

---

## 7. Security concerns (updated for ratified decisions)

**SEC‑1 Public endpoints surgically scoped ✅ guardrail.** Per‑node public IP on 443 only for Director and Concerto. Analytics has no public address. Controller and SASE Gateway WAN addresses accept UDP 4790, UDP 500, and UDP 4500 from the internet. Never implies open SSH, other mgmt ports, internal headend ports, or IPv6. Security report lists every public endpoint.

**SEC‑2 SSH default‑closed & allowlisted ⚠ blocking.** Public SSH off by default; enabling requires explicit flag + admin CIDR(s) + rejection of `0.0.0.0/0` + prominent plan/report display. This matters **more** under DR‑8 (see SEC‑5).

**SEC‑3 Inter‑node ports peer‑scoped, not "any" ⚠.** Director HA/cluster, Concerto cluster, Analytics DB/search, VMS K8s ports restricted to specific peer IPs / SGs (§23). Encoded in §13.

**SEC‑4 Secure‑Mode/FIPS are app‑layer; Terraform must not break them ⚠.** Open IPsec 500/4500 + ESP for HA; be able to keep SSH closed. FIPS is signaled by D/A/C image naming (DR‑4); **do not claim** a deployment is FIPS/STIG/secure‑mode compliant by image choice alone — distinguish capable / bootstrapped / configured / validated (§28).

**SEC‑5 Uniform `admin`/`versa123` bootstrap raises stakes ⚠ blocking‑adjacent.** Every node is reachable with a well‑known credential at bootstrap. Therefore: (a) the **management interface must not be publicly SSH‑reachable** during bootstrap — Ansible reaches nodes via the primary Director / private path, not public SSH; (b) the **bootstrap window must be short** and Ansible must **rotate immediately** (DR‑9); (c) `versa123` never appears in code/VCS/inventory/reports/logs/outputs; the Ansible runner receives it out‑of‑band via its own secret mechanism (the Terraform handoff carries **username `admin` only**). **Upside:** because bootstrap is password‑only (no keypair/password passed to a resource), the secret should **not** land in Terraform state.

**SEC‑6 Cloud VOS public‑IP hygiene ⚠.** For CMS‑connector cloud VOS, surface the required post‑onboard actions: remove eth0 public IP, change `admin`/`versa` passwords (Director then manages via overlay).

**SEC‑7 Local state must be protected ⚠ (revised per DR‑11).** V1 uses **local state**; it can contain IPs/IDs/provider values. Mandate: `.gitignore` the state and any plan files; restrict file permissions; never commit; treat plan files as sensitive. No locking exists, so serialize runs. (Remote/encrypted/locked state is a future‑version enhancement.)

**SEC‑8 Public IP ≠ open SSH ⚠.** Directors and Concerto have public IPs for 443 (not 22). Controllers and SASE Gateways have public WAN IPs for UDP 4790, UDP 500, and UDP 4500 (not mgmt, not SSH).

**SEC‑9 Disconnected/air‑gapped provenance ⚠.** Image checksum/provenance validated in the **sibling image‑prep workflow** (§27), not inside `apply`; Terraform consumes verified references (DR‑3 checksums).

---

## 8. Recommended terminology (conceptual model)

Unchanged from Rev 1 — used consistently across all deliverables. Key entries: **Environment type** (one per root deployment), **Administrative boundary** (one per root deployment), **Deployment** (one root config + local state), **Logical site** (profile placement group) vs **Physical location** (provider place), **Failure domain** (independence requirement), **Component type**, **Infrastructure role vs Application role** (one VOS image → Controller/Hub/Service‑VNF), **Personality** (Analytics), **Network role** (MGMT/CTRL/REPL/WAN1/WAN2/LAN1/LAN2/DMZ), **Ownership mode** (`create`/`use_existing`/`import`), **Profile**, **Handoff/manifest**. *Disambiguate infra‑cluster (vSphere/Proxmox/Nutanix/OpenShift compute cluster) from Versa‑cluster (Director/Concerto/Analytics application cluster).*

---

## 9. Component & release matrix (ratified)

| Component | Image / OS | Clustering / HA | Count (ratified) | Interfaces (confirmed roles) | Version handling |
|---|---|---|---|---|---|
| **Director** | User‑supplied; Ubuntu‑18.04‑based | **23.1: P/S/arbiter cluster, ≤4+arbiter** | {1..4}+arb | eth0 MGMT(public 443) + eth1 CTRL; **+DMZ optional** | recorded; advisory; **FIPS name‑check applies** |
| **Director arbiter** | same | 23.1 role (≠ Concerto arbiter) | 0–1 / cluster | southbound(+mgmt) | as Director |
| **Concerto** | User‑supplied; **13.1**; ISO/QCOW2 | P/S/arbiter; all‑primary or PSA; **≤9 (4P+4S+1A)** | 1..9 | 2 NICs: MGMT(443) + CTRL/cluster | recorded; advisory; **FIPS name‑check applies** |
| **Concerto arbiter** | same | separate role | 0–1 / cluster | as Concerto | as Concerto |
| **Analytics** | User‑supplied; Ubuntu‑18.04‑based | analytics+search(+log‑fwd,+aggregator); 4‑node recommended | per profile (aggregate scale) | eth0 MGMT(443) + eth1 CTRL/**REPL** | recorded; advisory; **FIPS name‑check applies** |
| **Analytics personalities** | — | analytics/search/log‑forwarder/aggregator; "standalone"=single node | per profile | — | — |
| **Service VNF** | **VOS** (shared image) | VOS pair | per profile | eth0 MGMT + `vni-0/0` CTRL + `vni-0/1` WAN1 | **no FIPS name‑check** (single image) |
| **Controller** | **VOS** (shared image) | active/active pair | per profile | eth0 MGMT + `vni-0/0` CTRL + `vni-0/1` WAN1 | **no FIPS name‑check** |
| **Hub Controller** | **VOS** (shared image) | pair; **+8 control cores** | per profile | eth0 MGMT + `vni-0/0` WAN1 + `vni-0/1` WAN2‑or‑LAN1 + `vni-0/2` LAN1 | **no FIPS name‑check** |
| **VMS** | User‑supplied; **5.3**; AMI/ISO/OVA/QCOW2; **Kubernetes** | control + worker; K8s quorum | **1 (lab) or ≥3 (HA)** | mgmt(8091) + southbound(1376/310x) | **always FIPS; no name‑check** |

**FIPS validation rule (DR‑4):** a deployment‑level `fips_mode` governs Director/Analytics/Concerto — if `fips_mode=true`, each of their image names **must** contain `fips`; if `false`, **must not**; the three must agree. **VMS and VOS are exempt** (VMS always FIPS; VOS one image). *(Mechanism: explicit `fips_mode` flag + name‑consistency validation — **ratified, DR‑13**.)*

**Release quick view (23.1 only; 22.1 is out of scope):**

| Capability | 23.1 |
|---|---|
| Director HA | **Container cluster** P/S/arbiter (Swarm/Gluster/Kafka/PgSQL/IPsec); WebSSH per node from 23.1.2 |
| Director REST‑peer 9182/9183 inbound between HA members | yes |
| Concerto | **13.1** |
| VMS | **5.3** |
| VOS interface layouts | §12 |

---

## 10. Provider capability matrix (all supported)

**Provider plugin is a candidate; version pinning deferred (Q‑D1).**

| Env type | Versa‑supported | Candidate provider | Native image | Inter‑site connectivity TF can create | Priority |
|---|---|---|---|---|---|
| **AWS** | ✅🟢 | `hashicorp/aws` | AMI | VPC peering, **Transit Gateway**, S2S VPN; **Direct Connect** pre‑exists | **1** |
| **KVM (libvirt)** | ✅🟢 | `dmacvicar/libvirt` (community) | QCOW2 | host/cluster networks only; **DCI pre‑exists** | **2** |
| **Proxmox** | 🟢 | `bpg/proxmox` (community) | QCOW2/raw | cluster networks only; DCI pre‑exists | **3** |
| **VMware vSphere/ESXi** | ✅🟢 | `hashicorp/vsphere` | OVA/OVF | port groups/NSX if present; physical DCI pre‑exists | **4** |
| **Azure** | ✅🟢 | `hashicorp/azurerm` | VHD | VNet peering, VPN GW, Virtual WAN; **ExpressRoute** pre‑exists | 5 |
| **GCP** | ✅🟢 | `hashicorp/google` | GCP image | VPC peering, Cloud VPN, NCC; **Interconnect** pre‑exists | 6 |
| **OCI** | ✅🟢 | `oracle/oci` | OCI image | DRG, Remote Peering, VPN; **FastConnect** pre‑exists | 7 |
| **Nutanix (AHV)** | 🟢 | `nutanix/nutanix` | QCOW2/raw/OVA | AHV networks only; DCI pre‑exists | 8 |
| **OpenShift / KubeVirt** | 🟢 | KubeVirt via `kubevirt`/`kubernetes` + CRDs | ContainerDisk/QCOW2 | cluster CNI only; DCI pre‑exists | 9 |

**Priority rationale:** brief fixes 1–4; 5–7 (Azure/GCP/OCI) reuse the cloud pattern AWS proves; 8–9 (Nutanix Prism API, KubeVirt VMs‑on‑K8s) diverge most from the common model and go last. **Rule (unchanged):** never pretend materially different providers behave identically; virtualization providers generally **cannot** create physical/WAN DCI — record connectivity ownership in the report (§19).

---

## 11. Image compatibility matrix

Formats per platform; **all references user‑supplied (DR‑3)**; FIPS handling per DR‑4.

| Component | AWS | Azure | GCP | OCI | KVM | vSphere | Proxmox/Nutanix/OpenShift |
|---|---|---|---|---|---|---|---|
| **Director** | AMI | VHD | image | image | QCOW2 | OVA/OVF | QCOW2/OVA/raw import |
| **Analytics** | AMI | VHD | image | image | QCOW2 | OVA/OVF | as above |
| **Controller/Hub/Service‑VNF (VOS)** | AMI | VHD | qcow2/image | image | QCOW2 | OVA/OVF | as above |
| **Concerto** | (confirm) | (confirm) | (confirm) | (confirm) | **QCOW2** | ISO/OVA | as above |
| **VMS** | **AMI** | (confirm) | (confirm) | (confirm) | **QCOW2** | **OVA/ISO** | as above |

**Record per component (DR‑3):** release family, image identifier/filename, version/build, format, checksum; **warn** on missing metadata; **never** assert cross‑component compatibility beyond DR‑2's advisory model. **FIPS:** name‑check Director/Analytics/Concerto only; VMS always FIPS; VOS single image. **Format priority (§26):** provider‑native ref → AMI/cloud‑native → QCOW2 → OVA/OVF → ISO (only where fully automated).

---

## 12. Network & interface matrix (CONFIRMED — DR‑7)

**Key principle:** interface layout is chosen by **application role**, not by image. Ordinary Controller and Service VNF differ from Hub Controller in vni→role ordering. Interface **order (Pos)** is a blocking validation.

### VOS roles (from the ratified template)

| Role | Pos | Interface | VOS idx | Logical role | Presence | Exposure | Purpose / ports |
|---|---|---|---|---|---|---|---|
| **Ordinary Controller** | 0 | `eth0` | — | MGMT | Required | Private | SSH 22, NETCONF 2022, REST 8443 from Director |
| | 1 | `vni-0/0` | 0/0 | **CTRL** | Required | Private | control to Director/Analytics/headend |
| | 2 | `vni-0/1` | 0/1 | **WAN1** | Required | Public‑capable | transport to branches: VXLAN 4790, IKE 500/4500, ESP, cert 8080 |
| **Hub Controller (3‑IF)** | 0 | `eth0` | — | MGMT | Required | Private | management |
| | 1 | `vni-0/0` | 0/0 | **WAN1** | Required | Public‑capable | WAN 1 |
| | 2 | `vni-0/1` | 0/1 | **LAN1** | Required | Private | LAN 1 (≥1 LAN required) |
| **Hub Controller (4‑IF)** | 0 | `eth0` | — | MGMT | Required | Private | management |
| | 1 | `vni-0/0` | 0/0 | **WAN1** | Required | Public‑capable | WAN 1 |
| | 2 | `vni-0/1` | 0/1 | **WAN2** | Required | Public‑capable | WAN 2 (4‑IF only) |
| | 3 | `vni-0/2` | 0/2 | **LAN1** | Required | Private | LAN 1 (required when `vni-0/1`=WAN2) |
| **Service VNF** | 0 | `eth0` | — | MGMT | Required | Private | management |
| | 1 | `vni-0/0` | 0/0 | **CTRL** | Required | Private | control to Director/Analytics/headend |
| | 2 | `vni-0/1` | 0/1 | **WAN1** | Required | Private | WAN 1 |

**Hub Controller rule (confirmed):** `eth0`=MGMT always; `vni-0/0`=WAN1 always; `vni-0/1`=WAN2 **or** LAN1; `vni-0/2` present **only** when `vni-0/1`=WAN2; ≥1 LAN required; 1–2 WAN allowed.

### Non‑VOS roles (confirmed from docs)

| Role | Pos | Interface | Logical role | Exposure | Notes |
|---|---|---|---|---|---|
| **Director** | 0 | `eth0` | MGMT | 443 Public; SSH Private | GUI/REST 443; HA sync |
| | 1 | `eth1` | CTRL | Private | southbound (2022, 8443, 9182/9183) |
| | (2) | `eth2` | **DMZ** | 443 Public | **Optional** hardening for internet‑facing Director (D‑7); not default in V1 |
| **Analytics** | 0 | `eth0` | MGMT | Private; SSH Private | REST 443; monitoring 8010/8020 |
| | 1 | `eth1` | CTRL/**REPL** | Private | intercluster DB/search + log ingest |
| **Concerto** | 0 | nic1 | MGMT | 443 Public; SSH Private | portal 443 |
| | 1 | nic2 | CTRL | Private | Swarm/overlay/Gluster/Kafka to Director/VMS |
| **VMS** | 0 | mgmt | MGMT | Limited | 8091 from Director/Concerto; K8s control |
| | 1 | southbound | CTRL | Private | MessageServer 1376/3101/3102 |

**Input‑model validations (§17):** no duplicate IPs; no unsupported overlaps; valid gateways/subnets; **required interfaces present in correct Pos order**; no accidental public exposure; no unsupported provider+interface combos (SR‑IOV/PCI‑passthrough per S‑02: VMXNET3 on vSphere, VirtIO on KVM; cloud auto‑handled). **IPv4‑only**, IPv6‑extensible data model. DNS/IPAM out of scope.

---

## 13. Security‑flow matrix (ratified interface roles)

Direction is relative to the **destination**. "Scope" = what §23 requires restricting to (peer IPs/SGs). Ports inbound to destination unless noted. Port data from S‑03; Controller vni roles per DR‑7.

| Src | Src net | Dst | Dst net | Proto | Port(s) | Purpose | Public/Private | Req/Opt |
|---|---|---|---|---|---|---|---|---|
| Admin/OSS/Internet | any | Director | eth0 MGMT | TCP | **443** | GUI/REST | **Public** | Req |
| Admin mgmt | allowlist | Director | eth0 | TCP | **22** | SSH | **Private (allowlist)** | Opt (default off) |
| Analytics/Concerto/VMS/peer‑Dir | headend | Director | MGMT/CTRL | TCP | 9182,9183 | REST mesh | Private | Req |
| Director peer | eth1 CTRL | Director peer | eth1 CTRL | TCP/IP50+UDP | 2377,4789,24007,49152:49200,9092+i,5432; IKE/ESP 500,4500 | HA/cluster | **Private (peer IPs)** | Req(HA) |
| Analytics | eth1 | Director | eth1 | TCP,UDP | 9182,9183 | →Director | Private | Req |
| Analytics | eth1 | Director | MGMT/CTRL | TCP,UDP | 20514 | alarms | Private | Req |
| Internet/Users | any | Concerto | MGMT | TCP | **443** | portal | **Public** | Req |
| Director & VMS | headend | Concerto | — | TCP | 9092+i / 9192+i | Kafka | Private | Req |
| Concerto peer | cluster | Concerto peer | cluster | TCP,UDP,ESP | 2377,7946,4789,24007,111,49152 | cluster/overlay/Gluster | **Private (cluster)** | Req |
| REST clients | eth0 | Analytics | eth0 | TCP | 443,8443 | REST | Public/Private | Req |
| Monitoring | eth0 | Analytics | eth0 | TCP | 8010,8020 | health | Private | Req |
| Analytics peer | eth1 | Analytics peer | eth1 | TCP | 7000,7001,7199,9042,9160,8983,2181,2888,3888 | cluster+repl | **Private (cluster)** | Req |
| VOS/collectors | eth1 | Analytics | eth1 | TCP/ICMP | user‑config + health | log ingest | Private | Req |
| Director | eth1 | Controller | eth0 / `vni-0/0` CTRL | TCP | 2022,8443 | NETCONF/REST | Private | Req |
| Branch/other VOS | WAN | Controller | `vni-0/1` WAN1 | UDP/IP50/UDP | **4790**, ESP, **500/4500** | SD‑WAN ctrl/data | **Public (WAN)** | Req |
| Branch/other VOS | WAN | SASE Gateway | `vni-0/0` WAN1 | UDP | **4790**, **500/4500** | SD‑WAN ctrl/data | **Public (WAN)** | Req |
| Branch/CPE | WAN | Controller | `vni-0/1` WAN1 | TCP | 8080 | cert/ZTP | Public (WAN) | Req |
| Director & Concerto | mgmt | VMS control | mgmt | TCP | **8091** | VMS mgmt | Private | Req |
| VMS peer | mgmt/inter | VMS peer | mgmt/inter | TCP | 6443,2379‑2380,10250,10256,10257,10259,30000‑32767 | K8s | **Private (cluster)** | Req |
| internal/ADC | southbound | VMS | southbound | TCP | 1376,3101,3102 | MessageServer | Private | Req |
| All nodes | mgmt | NTP/DNS/SMTP | as configured | UDP/TCP | 123,53,SMTP | time/name/mail | egress | Req/Opt |

**Public endpoints the report must list:** Director :443, Concerto :443, Controller and SASE Gateway WAN (:4790/UDP, :500/:4500, :8080). Analytics and Service VNF have no public address. **SSH :22 never public by default.** VMS has no public NIC in the ratified layout (`docs/03-interface-layout.md`).

---

## 14. Sizing‑profile approach (ratified additions)

**Static catalog profiles** (no dynamic sizing in V1). Format: **separate schema‑validated catalog** (YAML/JSON validated by a published JSON Schema in CI, provider‑neutral, diff‑reviewable, testable without credentials), consumed by OpenTofu. Profiles inherit **S‑02 sizing tiers** (250/500/1000/2500/3500 CPE; 5K/10K/20K) rather than inventing numbers.

**Schema fields (superset):** `name`, `version`, `description`, `release_applicability` (23.1 only), **`fips_mode`** (governs DR‑4 name‑check), `provider_restrictions`, `components[]` (type, count, **infra_role**, **app_role**, sizing_ref, storage_ref), `analytics{personalities[], counts, aggregator}`, `logical_sites[]`, `failure_domain_requirements`, `network_requirements[]`, `interface_requirements` (per‑role Pos/name/role from §12), `public_endpoints[]` (with **`publish_mechanism`** = direct_ip in V1; reserved for future LB), `overrides_allowed[]`, `custom` flag, `validation` block. **State: local (DR‑11).**

**Starter profiles (refine before implementation; not "Versa‑approved" unless a Versa doc confirms the exact topology):**

| Profile | Sites | Components | Tier |
|---|---|---|---|
| `lab-single-site` | 1 (`primary`) | 1×Director, 1×Analytics(standalone), 1×Controller, 1×Concerto, 1×VMS | ≤250 CPE lab |
| `prod-ha-single-site` | 1 + fault domains | 3×Director (P/S/arbiter), 2×Analytics (analytics+search), 2×Controller, 3×Concerto (P/S/arbiter), 2×Service VNF, 3×VMS (1 control + 2 worker), 1×SASE Gateway | ≤250 CPE |
| `prod-ha-dual-site` | 2 (`primary`,`secondary`)+`arbiter` | Directors+arbiter split across sites; Analytics cluster; Controllers per site; Concerto PSA | 1000–3500 CPE |
| `custom` | user‑defined | schema‑validated; **marked custom**; acknowledgment required; no "Versa‑approved" language | any |

**Pre‑apply plan/report must show (§36):** resolved topology, logical→physical mapping, counts/roles, Analytics personalities, interface assignments (with Pos order), created vs reused networks, **per‑node public endpoints**, security rules, image selections + FIPS status, sizing/storage, inter‑site connectivity ownership, Ansible path, and resources protected from destruction.

---

## 15. Assumptions register (updated)

| ID | Assumption | Risk if wrong |
|---|---|---|
| A‑1 | Public docs used here are the 23.1 set. Release 22.1 is out of scope. | Mitigated by tagging. |
| A‑3 | 23.1 Director = container cluster (≤4+arbiter). | Ratified; low. |
| A‑4 | Analytics "Replication" = southbound (eth1); no separate NIC unless a profile requires. | Role‑based model absorbs a dedicated segment if needed. |
| A‑5 | VOS interface layouts (§12) are the 23.1 layouts. | ✅ **Confirmed (DR‑12).** |
| A‑6 | All 9 providers supported (DR‑5). | Ratified. |
| A‑7 | Bootstrap uniform `admin`/`versa123`, Ansible rotates. | Ratified. |
| A‑8 | Terraform performs no Versa app config; `terraform-provider-versadirector` out of scope. | Ratified (DR‑9). |
| A‑9 | Director DMZ 3rd interface optional (not default). | Enable per profile if hardening requires. |
| A‑10 | Provider versions not pinned yet. | Pending Phase 3. |
| A‑11 | Image conversion/prep in sibling workflow, not a TF module. | Enforced. |
| A‑12 | State local (DR‑11); protected via gitignore/permissions/serialized runs. | Loss of state file = loss of TF management; document backup discipline. |

---

## 16. Blocking questions — CLOSED

All Rev‑1 blocking questions (B1–B9) are resolved; see the **Ratified Decision Register** above (DR‑1…DR‑11) and §3/§5. No blocking questions remain for Phase 3.

---

## 17. Deferred questions (do not block Phase 3)

| ID | Question | Default / note | Repo status (non-exhaustive) |
|---|---|---|---|
| Q‑D1 | OpenTofu min/tested version, Terraform range, per‑provider pins | Pin during Phase 3/4 after compatibility testing; generate lock files; document engine‑specific behavior. (Brief forbids premature pinning.) | `VERSIONS.md` — proven vs scaffold; full pin after more applies |
| Q‑D2 | Automated `import`/bulk discovery | Document manual import; ship `create`/`use_existing`; ownership‑mode field designed in now. | Manual import doc: `docs/operators/import-ownership.md`; automation **still deferred** |
| Q‑D3 | Analytics aggregator / multi‑cluster topologies | Single cluster now; aggregator/multi‑cluster later. | **Still deferred**; `prod-ha-single-site` is single-site HA only |
| Q‑D4 | YAML manifest in addition to JSON + inventory | JSON manifest + Ansible inventory + human report; add YAML if Ansible side prefers. | **`manifest.yaml` emitted** (Phase 7) |
| Q‑D5 | CI system + policy‑as‑code gates | Schema validation + `tofu validate`/`plan` in CI first; policy gates in Phase 6. | **Done** — `ci/`, Conftest, GitHub Actions |
| Q‑D6 | Snapshot/backup automation | Lifecycle `prevent_destroy` + explicit destroy/replace flags + confirmation vars now; provider snapshots later. | **Partial** — flags + `prevent_destroy` on proven nodes; snapshots **deferred** |
| Q‑D7 | Naming/label/tag standard | `deployment/site/role/component` convention, defined in Phase 3. | Implemented in core naming/tags |
| Q‑D8 | Offline docs/dependency manifest for air‑gap | Provider/module/image mirrors + offline docs in Phase 6. | **`docs/airgap.md`** |
| Q‑D9 | Inter‑site connectivity creation depth per provider | Create cloud‑native peering/VPN/TGW/DRG where APIs allow; require physical DCI + virtualization underlay to pre‑exist; record owner. | **Still deferred** / per-provider scaffold |
| Q‑D10 | Remote state (deferred by DR‑11) | Local state in V1; remote/encrypted/locked state = future version. | **Still deferred** (V1 local only) |

---

## 18. Minor confirmations (CLOSED) + Phase 3 readiness

All five previously‑open minor items are now resolved (DR‑12…DR‑16):
1. **VOS release** — ✅ layouts are for **23.1** only (DR‑12). Release 22.1 is out of scope.
2. **FIPS mechanism** — ✅ **explicit `fips_mode` flag** + name‑consistency validation (DR‑13).
3. **Service VNF** — ✅ **no LAN**; MGMT/CTRL/WAN1 only (DR‑14).
4. **VMS min‑HA** — ✅ **≥3 nodes** for HA; 1 for lab (DR‑15).
5. **Analytics scale model** — ✅ per site ≤4 analytics + ≤2 search + ≤8 log‑forwarders (14); primary + secondary → **≤28 total** (DR‑16).

**Phase 3 is fully unblocked.** With DR‑1…DR‑16 ratified and §12 confirmed, architecture can proceed. Recommended Phase‑3 agenda (per §39): root‑deployment boundaries; repository organization; **provider‑neutral core vs provider layer** module strategy (AWS first); profile catalog + JSON Schema; input/output/handoff schemas; validation strategy (blocking vs advisory, incl. FIPS name‑check and interface‑order checks); image lifecycle (sibling prep workflow + user‑supplied refs); **local** state strategy; secret handling (out‑of‑band `admin`/`versa123`, rotation handoff); testing strategy; and the Ansible integration contract. **First end‑to‑end target: AWS + `lab-single-site`.**

---

### Appendix A — §37 deliverable readiness

| §37 deliverable | Status |
|---|---|
| Requirements spec, terminology, source register | ✅ (this doc) |
| **Decision register** | ✅ (DR‑1…DR‑11) |
| Assumptions register | ✅ (§15) |
| Release compatibility / component validation matrices | ✅ (§9) |
| Provider capability / account‑boundary matrices | ✅ (§10, §8) |
| Image compatibility matrix | ✅ (§11; IDs user‑supplied) |
| Network & interface matrix | ✅ **confirmed** (§12) |
| Security‑flow matrix | ✅ (§13) |
| Sizing profiles / custom‑profile schema | Seeded (§14); catalog in `profiles/catalog/` (`lab-single-site`, `prod-ha-single-site`) |
| Input/output/handoff schema, validation rules | Phase 3 + `schemas/`; validators in `tools/` |
| State (local) / secret / lifecycle guidance | `docs/lifecycle.md`, `docs/08-implementation-status.md` |
| Provider‑add / contributor / operator docs | Phase 6+ — `docs/adding-a-provider.md`, `docs/operators/*` |

## Proposed decisions (pending ratification)

These are not in effect as ratified decisions. DR‑18 remains the pending Director/Analytics sizing proposal and is not reused here.

### DR‑19 (PROPOSED — not yet ratified)

**VMS elastic address on a cloud.** A VPC does not forward VRRP or gratuitous ARP, so an address that VMS only claims inside the guest never receives traffic. Reserve one address with `cidrhost` on the control node's CTRL subnet (`host_index` `-2` is the second address from the top; `10.21.1.254` on `10.21.1.0/24`) and attach it as a secondary private IP on that NIC. Emit it as `interfaces[].secondary_ips` with purpose `vms_elastic`. With one VMS control node the address does not fail over. No load balancer, no runtime API that moves the address, and no keepalived. `vms_ingress` is a reserved purpose and is not assigned until Versa says which node answers it. On a real L2 network the same address is reserved and emitted; VRRP can still run there because the cloud attachment is not required.

*End of Revision 2 requirements body. Implementation progress: `docs/08-implementation-status.md`. Terraform/OpenTofu code lives in this repository per later phases.*
