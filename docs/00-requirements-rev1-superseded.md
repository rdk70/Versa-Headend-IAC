# Versa Networks Headend IaC — Phase 1 & 2 Deliverable
### Research, Source Inventory, and Requirements Model (No code)

**Document status:** Superseded historical research. **Release 22.1, including 22.1.4, is out of scope.** Do not use this file for supported versions. Supported versions are release **23.1**, Concerto **13.1**, and VMS **5.3** (`docs/01-requirements-rev2.md`).

**Original status:** Draft for review · **Scope:** Phase 1 (research/source inventory) and Phase 2 (requirements/clarification) only · **Prepared by:** IaC architecture (research phase) · **Date basis:** Research conducted mid‑July 2026 against live `docs.versa-networks.com`.

---

## Status / confidence legend

Every preliminary constraint carries one of these tags, as required by the brief (§9):

| Tag | Meaning |
|---|---|
| ✅ **Confirmed** | Directly supported by authoritative Versa documentation retrieved during research. |
| 🟡 **Confirmed w/ qualifications** | Supported, but with release‑, scale‑, or context‑specific caveats. |
| 🟠 **Ambiguous / needs exact‑version confirmation** | Plausible and partially supported, but the *specific* claim (e.g., an exact maximum count) was not proven in the public docs and needs authenticated release docs or a Versa SE. |
| 🔴 **Contradicted** | Authoritative documentation contradicts the preliminary assumption. |
| ⚪ **Not found (public)** | Not located in authoritative public documentation; may exist behind the Versa authenticated portal. |

> **Sourcing caveat that shapes this entire document.** Versa's documentation site (`docs.versa-networks.com`) is **publicly readable** for the getting‑started / deployment / firewall articles used here, and several pages are current (the hardware/sizing page was last modified **2026‑07‑02**; the firewall page **2026‑05‑15**). However: (a) most public articles are written as **"Releases 20.2 and later"** and are *not* split by exact 22.1 vs 23.1 except where explicitly noted; (b) **exact image filenames, build numbers, checksums, marketplace/gallery listing IDs, precise cluster maxima, and secure‑mode/FIPS/STIG specifics** generally live behind the **authenticated portal, release notes, or a Versa SE**, which this research **cannot access**. Wherever the brief asks to "validate against exact‑version official Versa documentation," items that depend on gated content are tagged 🟠 or ⚪ rather than ✅. This is deliberate and per §2/§40 ("do not invent missing Versa requirements").

---

## 1. Executive summary

This engagement builds an OpenTofu‑primary (Terraform‑compatible) IaC solution that **provisions** Versa headend infrastructure and performs **only minimal bootstrap** to make nodes reachable; a **separate Ansible** solution performs Versa application configuration. Phase 1–2 is research and requirements only — no HCL, no module hierarchy, no provider implementations.

**What the research confirmed (high confidence):**

- The Versa headend is the **DCA complex** (Director, Controller, Analytics) plus **Concerto** (orchestration layer above DCA) plus **VMS** (Versa **Messaging** Service — a Kafka/Kubernetes message bus, *not* "Management System"). ✅
- **Redundancy model is component‑specific:** Director pairs run **active/standby**; Controller pairs run **active/active**; Analytics scales as a **cluster** of analytics‑type + search‑type (+ log‑forwarder, + aggregator) nodes. ✅
- **Director HA changed fundamentally between 22.1 and 23.1.** 22.1.x uses a classic **two‑node active/standby** (NCS + PostgreSQL replication). 23.1.x re‑architects Director into a **Docker‑Swarm + GlusterFS + Kafka + PostgreSQL cluster with primary / secondary / arbiter roles.** This is the single most important release‑specific fact for the whole project and is authoritatively confirmed by the release‑split firewall tables. ✅
- **Controller and Hub Controller are VOS instances** ("a Versa Controller device is simply a VOS instance"), which validates the brief's §11 treatment. ✅
- Concerto is a **primary/secondary/arbiter cluster** (all‑primary in a single AZ, or PSA across zones), documented up to a **9‑node cluster = 4 primary + 4 secondary + 1 arbiter.** ✅

**The most consequential correction to the brief's assumptions:**

- 🔴 **The brief's premise that "different components may run different version strings" is only partly true, and is directly contradicted for the DCA complex.** Versa states plainly: **"All headend components must run the same Versa software version"** — meaning **Director, Controller, and Analytics must match.** What *legitimately* carries independent version strings are **Concerto** (its own track, e.g., 10.x/11.x) and **VMS** (its own track, e.g., 5.1.1+). So the validation model must **enforce equality across DCA**, while **allowing** Concerto and VMS to differ — the opposite of a blanket "any component can differ" rule. This reshapes §8 validation logic and is detailed in §5 and §9.

**What must be resolved before architecture can be finalized (blocking):** the exact 23.1 **Director cluster maximum** (the brief's "4 members + arbiter" is not proven); whether **Proxmox / Nutanix AHV / OpenShift‑KubeVirt are even Versa‑qualified** (research indicates they are **not** on Versa's qualified platform list — a major scoping fact, see §5/§10); the authoritative **per‑component image formats and marketplace availability** for 22.1/23.1; and the **bootstrap credential contract** per component/release. Full list in §16.

**Recommended near‑term path:** proceed to Phase 3 architecture for **AWS first** (fully Versa‑qualified, richest provider APIs), designing the logical model around the confirmed component/interface/port facts below, while treating KVM/vSphere as the second wave and explicitly flagging Proxmox/Nutanix/OpenShift as **"community/unsupported‑by‑Versa"** pending confirmation.

---

## 2. Confirmed requirements (authoritative)

These are supported by retrieved Versa documentation and can be treated as design‑stable (subject only to future doc revisions).

**C‑1 Headend composition ✅** — Headend = Director + Analytics + Controller (DCA) + Concerto; VMS is an additional messaging component. Concerto "sits above" and uses the DCA complex. *(Headend Overview; Components; Concerto Overview.)*

**C‑2 Redundancy semantics ✅** — Director pair = active/standby; Controller pair = active/active; Analytics nodes are data(analytics)‑type or log(search)‑type and both participate; a **four‑node Analytics cluster is recommended** for redundancy. *(Headend Overview.)*

**C‑3 Placement guidance ✅** — Place redundant nodes in **different fault domains**; use a **second data center / AZ** for site redundancy; honor VM anti‑affinity, power, and uplink redundancy. This validates the §14 logical‑site / failure‑domain model. *(Headend Overview → Deployment Planning.)*

**C‑4 DCA version equality ✅ / 🔴 vs brief** — "All headend components must run the same Versa software version" (Director, Controller, Analytics). *(Hardware & Software Requirements → Software Requirements.)*

**C‑5 Concerto & VMS independent version tracks ✅** — Concerto has its own release numbering (e.g., 10.1.1, 11.3.1) with an explicit DCA‑compatibility statement (Concerto 10.1.1 works with DCA 20.2.3+ but **not** DCA 21.1.1). VMS is documented "for Releases 5.1.1 and later." *(Software Requirements; VMS Install; Firewall Requirements.)*

**C‑6 Controller/Hub = VOS ✅** — "A Versa Controller device is simply a VOS instance." Supports §11 (treat Controller/Hub Controller as standard VOS VM deployments differing by role, not image). *(Firewall Requirements → VOS Device.)*

**C‑7 Northbound/Southbound interface convention ✅** — On **Director and Analytics**, **eth0 = northbound (management/REST/OSS)** and **eth1 = southbound (control to headend/branch)**. Director and Analytics are **management/control‑plane only and route no data plane**; only VOS routes data. *(Firewall Requirements — interface definitions.)*

**C‑8 Analytics cluster networking ✅** — Analytics inter‑cluster DB/search/coordination (Cassandra 7000/7001/7199/9042/9160, Solr 8983, ZooKeeper 2181/2888/3888) runs on the **southbound** network; cluster membership is keyed to **eth1** addresses (per `/etc/hosts` mapping in the 23.1.1 cluster procedure). This is where the brief's "Replication" network role concretely lives. *(Firewall Requirements; Configure Analytics Cluster Nodes.)*

**C‑9 Director 23.1 is a container cluster ✅** — 23.1+ Director uses Docker Swarm (2377), overlay (4789), GlusterFS (24007, 49152:49200), Kafka (9092+i), PostgreSQL (5432), and StrongSwan IPsec (500/4500) **between cluster nodes**, with **primary/secondary/arbiter** roles and per‑node WebSSH from 23.1.2. *(Firewall Requirements → Director 23.1+; Access the Versa CLI.)*

**C‑10 Director 22.1 HA is two‑node ✅** — 22.1.x active/standby uses NCS ports 4566/4570 and PostgreSQL 5432 between the two nodes; 22.1.4 SR (2025‑08‑18) enables a **secure HA channel by default** (IPsec IKE/ESP 500/4500). Enabled via `request vnmsha actions enable-ha …`. *(Firewall Requirements → Director 22.1.4 and earlier; Academy HA guide.)*

**C‑11 Concerto clustering ✅** — Roles primary/secondary/arbiter; **all‑primary** (single AZ) or **PSA** (geo‑redundant); **3‑node minimum**, up to **9‑node = 4 primary + 4 secondary + 1 arbiter**. Concerto image is **ISO or QCOW2**; each node needs **two NICs** (northbound + cluster). Uses Docker Swarm (2377/7946), overlay (4789), GlusterFS (24007/111/49152), Kafka toward Director/VMS (9092+i, 9192+i), HTTPS 443, SSH 22. *(Install Concerto; Firewall Requirements → Concerto.)*

**C‑12 VMS is a separate Kubernetes component ✅** — Kafka/Kubernetes message bus between Versa products and third parties (AD, Panorama, OAM). **Control nodes + worker nodes.** Images: **AMI, ISO, OVA, QCOW2** (all four). Mgmt HTTPS 8091 (from Director & Concerto), ingress 443, RADIUS 1813, MessageServer 1376/3101/3102, K8s control ports (6443, 2379‑2380, 10250/10256/10257/10259), NodePort 30000‑32767, SSH 22. *(Install & Configure VMS; Firewall Requirements → VMS.)*

**C‑13 Public 443 / restricted SSH is Versa's own posture ✅** — Director GUI **HTTPS 443 inbound on northbound "from any host"**; Concerto HTTPS 443 "external access"; Analytics REST 443 northbound. Versa's hardening guidance **explicitly** says open **SSH 22 only for authorized management IPs** and restrict inter‑Director ports to the peer's IP. This validates §21/§22 (443 public‑capable; SSH default‑closed/allowlisted). *(Firewall Requirements; Additional Security Hardening.)*

**C‑14 Director↔branch control path ✅** — Director reaches CPEs via **NETCONF over SSH on TCP 2022** and REST on 8443, **through the Controller** (Director → Controller → branch). REST API among Director/Analytics/Concerto/VMS/peer‑Directors on **9182/9183**; Director receives Analytics alarms on 20514. This supports the §24 "Ansible → primary Director → other components" model at the network layer. *(Firewall Requirements → Director; Troubleshoot Director↔Appliance.)*

**C‑15 Officially qualified platforms ✅ (and the notable omissions)** — Versa's supported VM/cloud platform list: **AWS (AMI), Azure (VHD), GCP, OCI, KVM, VMware vSphere 5.5–7.0, Hyper‑V (qualified via Azure)**; Director/Analytics run on **Ubuntu 18.04**. **Proxmox, Nutanix AHV, and OpenShift/KubeVirt are absent** from Versa's qualified list — see §5 ambiguity D‑1. *(Hardware & Software Requirements → General; VOS datasheet.)*

**C‑16 Default credentials exist and must be rotated ✅** — For cloud‑hosted VOS nodes, Versa **explicitly instructs changing the default passwords for the `admin` and `versa` accounts**, and (for CMS‑connector cloud branches) removing the eth0 public IP post‑deploy so Director manages via the SD‑WAN overlay. Versa's own `netconf-check.sh` example uses password **`versa123`**. Default credentials for Director/Analytics/Concerto are **"contact Versa Support"** in the install guides (not published openly). *(Firewall Requirements → Branch/Hub note; Install on KVM; Troubleshoot Director↔Appliance.)*

**C‑17 Secure Mode exists as a Director configuration ✅** — Versa documents "Enable Secure Mode" for Director. This is an **application‑layer** capability (Ansible domain), which reinforces the §6 boundary: Terraform must **not** violate secure mode (e.g., must be able to prohibit default‑password auth and keep SSH closed), but does **not** itself "enable secure mode." *(Firewall Requirements → Additional Information → Enable Secure Mode.)*

---

## 3. User (brief) requirements requiring validation

These are the brief's preliminary assumptions, each tagged and annotated. **None should be treated as authoritative until confirmed** per §9/§40.

| # | Brief assumption (§) | Status | Finding / what to confirm |
|---|---|---|---|
| V‑1 | Director **1–5** nodes (§9) | 🟠 | 22.1 = 2‑node (P/S). 23.1 introduces P/S/arbiter clustering; a **3‑node** cluster is documented. A single‑cluster **max of 5** is **not confirmed**; larger scale is achieved with **multiple Director pairs/clusters** (e.g., sizing shows 6 pairs for 20K CPE), not one 5‑node cluster. Confirm the 23.1 single‑cluster max. |
| V‑2 | "22.1 allows **two** Director cluster members" (§9) | ✅ | Confirmed (active/standby pair). |
| V‑3 | "23.1 allows **up to four** Director members **+ arbiter**" (§9) | 🟠 | 23.1 **does** add primary/secondary/**arbiter** clustering (✅ that arbiter exists). The specific **"four members + arbiter"** maximum was **not found**; documented example is 1P+1S+1A. **Confirm exact max.** |
| V‑4 | Concerto **1–5** nodes; "four members + arbiter" (§9) | 🟡 | Concerto clustering confirmed **up to 9 nodes (4P+4S+1A)** — so the "5" ceiling is **too low** and "four members + arbiter" **undercounts**. Adjust profile ceilings to reflect ≤8 data‑bearing + 1 arbiter. |
| V‑5 | Analytics **1–28** nodes (§9) | 🟠 | Node **types** confirmed (analytics/search/log‑forwarder/aggregator). A single cluster is up to **6** (4 analytics + 2 search) per 2,500‑CPE tier; **8 log‑forwarders/region**; **2–3 aggregators**. "28" is plausible only as an *aggregate*; **no authoritative single hard cap of 28 found.** Confirm the intended counting model (per‑cluster vs deployment‑total). |
| V‑6 | Service VNF **1–3** (§9) | ⚪ | "Service VNF" appears in headend design (service‑side routers) but a definitive **1–3** count was not located. Confirm. |
| V‑7 | Controller **1–4** (§9) | 🟡 | Controllers deploy in **active/active pairs**; sizing shows **many** controllers at scale (e.g., 8–32 for large tiers). "1–4" is a reasonable **small‑profile** bound but is **not a product maximum.** Treat as profile‑level, not product‑level. |
| V‑8 | VMS **1–2** (§9) | 🟠 | VMS is a **Kubernetes cluster** with **control + worker** nodes; HA K8s control planes imply **odd ≥3** for quorum. "1–2" likely reflects a minimal lab. Confirm supported VMS topologies/min‑HA. |
| V‑9 | Hub Controller **1–4** (§9) | 🟡 | Same as Controllers (VOS). Confirm any hub‑specific cap; note hubs need **+8 control‑plane cores**. ✅ (extra cores confirmed) |
| V‑10 | Analytics personalities: **standalone / analytics / search / log forwarder** (§10) | 🟡 | **analytics, search, log‑forwarder** confirmed (plus **aggregator**, which the brief omits). **"standalone"** as a named personality was **not found** — likely a single all‑in‑one node. Confirm naming; **consider adding "aggregator."** |
| V‑11 | Hub Controller **3/4‑interface** layout, `eth0`=Mgmt / `vni-0/0`=WAN1 / `vni-0/1`=WAN2‑or‑LAN1 / `vni-0/2`=LAN1 (§12) | 🟠 | Interface **roles** (mgmt eth0 + WAN/transport + LAN/southbound) are consistent with docs; **`vni-0/x` VOS naming** is the correct pattern. The **exact index→role mapping** must be validated against the **specific VOS image/release** interface docs. |
| V‑12 | Ordinary Controller interface layout (§12) | 🟡 | Firewall doc implies Controller uses **eth0 (mgmt) + southbound (to Director/Analytics) + WAN (to branches, VXLAN 4790 / IKE 500,4500)** → **3 NICs** (matches "3 vNICs" in cloud sizing). Confirm precise vni mapping per image. |
| V‑13 | VMS image types AMI/QCOW2/OVA/ISO (§13) | ✅ | Confirmed all four. |
| V‑14 | Network roles: Mgmt/Northbound, Control/Southbound, Replication, WAN1, WAN2, LAN (§17) | 🟡 | Northbound & Southbound ✅. **"Replication"** maps to the **Analytics southbound intercluster** traffic (Cassandra/ZooKeeper) — it is generally the **same southbound network**, not necessarily a separate NIC. Confirm whether any profile needs a **dedicated** replication segment vs. reusing southbound. |
| V‑15 | Public HTTPS for Director/Concerto; public WAN for Controller/Service‑VNF (§20/§21) | ✅ | 443 public‑capable for Director/Concerto/Analytics; Controllers expose WAN (IKE/ESP/VXLAN) publicly. Confirmed posture. |
| V‑16 | Bootstrap `admin` / `versa123`, rotate immediately (§25) | 🟡 | `versa123` is a **real known default** (VOS/branch; used in Versa's own scripts) and Versa **mandates rotation** for cloud VOS ✅. But the default **varies by component/release**, and Director/Analytics/Concerto defaults are **gated ("contact Support")**. Do **not** hardcode; treat as an injected secret; confirm per‑component defaults from release docs. |

---

## 4. Source inventory (source register — starter set)

All URLs below were retrieved during this research. Dates are the page's `modified_time` where available.

| ID | Title | URL | Modified | Applic. release | Used for | Confidence |
|---|---|---|---|---|---|---|
| S‑01 | Headend Overview | docs.versa-networks.com/Getting_Started/…/Headend_Basics/01_Headend_Overview | 2025‑11‑05 | 20.2+ | Composition, redundancy, placement | High |
| S‑02 | Hardware & Software Requirements for Headend | …/Headend_Basics/Hardware_and_Software_Requirements_for_Headend | **2026‑07‑02** | 20.2+/23.1.1+ | Sizing, NIC counts, version‑equality, platforms, VMS | High |
| S‑03 | Firewall Requirements | …/Deployment_Basics/Firewall_Requirements | **2026‑05‑15** | split 22.1.4−/23.1+ | **Ports, release‑split Director HA, per‑component flows** | High |
| S‑04 | Install Concerto | …/Versa_Concerto_Orchestrator/01_Getting_Started/Install_Concerto | 2026‑06‑12 | current | Concerto cluster roles, 9‑node, images, NICs | High |
| S‑05 | Access the Versa CLI | …/Common_Configuration/Access_the_Versa_CLI | 2026‑06‑15 | 23.1.1/.2 | Director P/S/arbiter nodes, WebSSH | High |
| S‑06 | Configure Analytics Cluster Nodes (Director UI) | …/Initial_Configuration/Configure_Analytics_Cluster_Nodes_from_the_Director_UI | 2026‑01‑05 | 23.1.1 | Analytics eth0/eth1, cluster /etc/hosts, node types | High |
| S‑07 | Install & Configure VMS | …/Versa_Messaging_Service_(VMS)/…/Install_and_Configure_VMS | 2025‑08‑14 | 5.1.1+ | VMS images, K8s, services | High |
| S‑08 | SD‑WAN Headend Design Guidelines | …/Integrations_and_Solutions/SD-WAN_Design/02_SD-WAN_Headend_Design_Guidelines | 2026‑04‑16 | current | Northbound sync, DMZ 3rd‑interface for public Director | High |
| S‑09 | Install on KVM | …/Installation/Install_on_KVM | 2025‑01‑14 | current | KVM qcow2, virtio/e1000, default‑cred handling | Med‑High |
| S‑10 | Consolidated SD‑WAN Design Guide | …/SD-WAN_Design/00_Consolidated_SD-WAN_Design_Guide | 2022‑08 | 20.2+/22.1.1 note | UDP 4790 data plane, CGNAT port range | Med |
| S‑11 | Troubleshoot Director↔Appliance Reachability | academy.versa-networks.com/docs/troubleshoot-director-to-appliance-reachability | 2025‑12‑05 | current | NETCONF 2022 path; `versa123` in example | Med (academy) |
| S‑12 | VOS datasheet (SecureSDWanWorks mirror) | securesdwanworks.com/vos.asp | n/a | n/a | Image formats per platform | Low‑Med (mirror) |
| S‑13 | **GitLab** `versa-networks/terraform_automation` | gitlab.com/versa-networks/terraform_automation | created 2022‑03‑03 | pre‑22.1 | Example only — see §6 | Low (example) |
| S‑14 | **GitHub** `versa-networks/devops` (`/cf`, `/terraform`) | github.com/versa-networks/devops | pre‑22.1 | pre‑22.1 | Example CF/TF only — see §6 | Low (example) |
| S‑15 | **GitHub** `versa-networks/terraform-provider-versadirector` | github.com/versa-networks/terraform-provider-versadirector | — | — | **App‑config provider — out of infra scope (see §5 boundary B‑7)** | Info |
| S‑16 | GitLab `versa-networks/terraform-gcp-headend` | gitlab.com/versa-networks (project list) | created 2021‑10 | pre‑22.1 | Example only | Low (example) |

**Still to be sourced (require authenticated portal / release notes / Versa SE):** exact 22.1 & 23.1 **release notes**; per‑release **image filenames + checksums**; **marketplace/gallery listing IDs** (AWS AMI IDs, Azure VHD/plan, GCP image, OCI image); **Secure Mode / FIPS / STIG** exact requirements; **Analytics max cluster size** and **Director 23.1 cluster max**; **Service VNF** definitive sizing/counts; **marketplace copy/redistribution terms**.

---

## 5. Contradictions and ambiguities

**D‑1 (major) — Versa qualification of virtualization targets vs. the brief's provider list. 🔴/🟠** The brief lists **Proxmox, Nutanix, OpenShift** as first‑wave targets, but Versa's **qualified platform list does not include Proxmox, Nutanix AHV, or OpenShift/KubeVirt.** Versa qualifies **AWS, Azure, GCP, OCI, KVM, VMware vSphere, Hyper‑V**. *Implication:* deployment onto Proxmox/Nutanix/OpenShift is technically feasible (QEMU/KVM‑ or OVA‑based) but would be **"community / not Versa‑supported."** This is a scoping decision the user must make (see Q‑B4). *This is the biggest gap between the brief and authoritative reality.*

**D‑2 (major) — "Components may have different versions" (brief §8) vs "all headend components must run the same version" (Versa). 🔴** Resolution: **enforce equality across DCA (Director+Controller+Analytics)**; **permit** Concerto and VMS to carry their own compatible versions. Validation must therefore be **two‑tier**, not "anything goes." (See §9.)

**D‑3 — Director "cluster members + arbiter" maximum. 🟠** 23.1 introduces P/S/arbiter clustering (confirmed), but the exact single‑cluster maximum ("4+arbiter") is **unproven**; large scale uses multiple pairs. Blocks profile ceilings for large HA Director designs.

**D‑4 — Concerto ceiling in brief (5) vs documented (9). 🟡** Brief undercounts; raise to reflect 4P+4S+1A.

**D‑5 — Analytics "28" and "standalone" personality. 🟠/⚪** Counting model unclear; "standalone" name unconfirmed; brief **omits "aggregator,"** which the docs treat as first‑class at scale.

**D‑6 — "Replication network" as a distinct role. 🟡** In practice Analytics intercluster/replication traffic rides the **southbound** network (eth1). Whether any profile needs a *physically separate* replication segment is unconfirmed.

**D‑7 — Public Director requires a *third* interface / DMZ. 🟡 (adds nuance to §12/§20)** The Headend Design guide states that where Director is reachable **directly from the internet** (cloud‑hosted), you should use a **third, dedicated DMZ interface** to separate **Director‑sync** traffic from **public user access.** This means a public‑facing Director may need **3 NICs (northbound‑sync + southbound + DMZ/public)**, which the brief's public‑443 model should account for. Confirm against 22.1/23.1 cloud reference designs.

**D‑8 — Hub Controller exact interface indices. 🟠** Roles are consistent; exact `vni-0/x`→role mapping needs image‑level confirmation.

**D‑9 — Bootstrap default per component. 🟡** `versa123`/`admin`/`versa` real for VOS; Director/Analytics/Concerto defaults are gated. The single "admin/versa123 everywhere" assumption is **too simple**.

**D‑10 — Terraform vs OpenTofu engine behavior & provider licensing. 🟠 (deferred, see §17)** Per §7 the brief forbids finalizing versions before compatibility research; several likely providers are **community‑maintained** (libvirt/Proxmox/KubeVirt) with differing OpenTofu‑registry availability. Not a contradiction — an open research item.

---

## 6. Potentially outdated examples

**All discovered Versa example repos predate release families 22.1/23.1 and must be treated as reference only, never copied.**

| Example | Signal of staleness | Verdict |
|---|---|---|
| `terraform_automation` (S‑13) | Created **2022‑03**; 1 branch, **0 tags**, 62 commits; lab‑style. Predates 23.1 Director clustering entirely. | **Reference only.** Re‑derive against current sizing/firewall docs. Do not assume its network/security model matches 23.1. |
| `devops` `/cf` + `/terraform` (S‑14) | Historical CloudFormation & per‑env TF examples; pre‑22.1. | **Reference only** for AWS resource shape; re‑validate AMIs, instance types (sizing now specifies **c5n.4xlarge** for controllers, **c5.4xlarge** for Director/Analytics, etc.), and security groups. |
| `terraform-gcp-headend` (S‑16) | Created **2021‑10**. | **Reference only.** |
| Lab images seen in the wild (`16.1R2S9` qcow2, EVE‑NG/PnetLab guides) | Release **16.1** — **many** generations behind 22.1/23.1. | Ignore for sizing/format; useful only to see the qcow2/virtio packaging pattern. |
| `terraform-provider-versadirector` (S‑15) | This is an **application‑config** provider (Director API objects). | **Out of scope** for the infra layer — that work belongs to **Ansible** per §6 (boundary B‑7). Flag so it isn't accidentally pulled into provisioning. |

**Rule for the project:** every example must be re‑checked for **age, applicable release, provider versions, security posture, known limitations, production suitability, and maintenance status** (§2) before any pattern is reused. Default posture: **derive from current docs (S‑02/S‑03), not from examples.**

---

## 7. Security concerns

**SEC‑1 Public 443 is legitimate but must be surgically scoped. ✅ design / ⚠ guardrail.** Versa's own posture allows Director/Concerto/Analytics **443 from any host**, but the IaC must ensure this **never** implies open SSH, open management ports, open internal headend ports, open WAN, or any IPv6 (§21). The plan/report must **prominently list every public endpoint** and the exact port (443/TCP only).

**SEC‑2 SSH must be default‑closed and allowlisted. ⚠ blocking guardrail.** Versa hardening explicitly says open **22/TCP only to authorized IPs**. Enforce: public SSH **off** by default; enabling requires explicit flag **+** admin CIDR(s) **+** rejection of `0.0.0.0/0` **+** prominent plan/report display **+** secure‑mode/FIPS/STIG compatibility check (§22).

**SEC‑3 Inter‑node ports are broad but must be peer‑scoped, not "any." ⚠.** Director HA (22.1: 4566/4570/5432; 23.1: 2377/4789/24007/49152:49200/9092+i/5432/500/4500), Concerto cluster, Analytics Cassandra/ZooKeeper/Solr, and VMS K8s ports are **wide** but Versa says restrict them to the **specific peer/headend IPs or security groups** (§23). "All ports among headend" ≠ internet‑open. The security‑flow matrix (§13) encodes source/destination scoping.

**SEC‑4 Director secure‑HA and Secure Mode are app‑layer; Terraform must not break them. ⚠.** 22.1.4+ enables IPsec HA by default; Secure Mode is a Director config. IaC must (a) open the right IPsec ports (500/4500 + ESP), and (b) be able to **prohibit default‑password auth** and keep SSH closed for secure‑mode/FIPS/STIG profiles (§25/§28). IaC must **not claim** a deployment is FIPS/STIG/secure‑mode compliant merely by image choice (§28) — only "capable / bootstrapped‑for / configured‑for / validated" as distinct states.

**SEC‑5 Bootstrap secret must never touch code, VCS, inventory, reports, or logs. ⚠ blocking.** `versa123` (or any injected bootstrap secret) must be **sensitive‑marked, injected at runtime, excluded from the Ansible handoff and human report**, and Ansible must **rotate it immediately** (§25). Note the **state‑exposure risk** (SEC‑7).

**SEC‑6 Cloud VOS public‑IP hygiene. ⚠.** Versa instructs **removing the eth0 public IP** on CMS‑connector cloud VOS after onboarding (Director manages via overlay) and **changing `admin`/`versa` passwords**. The IaC/handoff should surface this as a required post‑bootstrap action.

**SEC‑7 State will contain sensitive values. ⚠ blocking for production.** Provider resources persist IPs, resource IDs, and possibly injected secrets/keys into state. Mandate encrypted, access‑controlled, locked **remote state** for production; local state only for lab (§29/§30). Explicitly enumerate which providers may store the bootstrap secret or generated keypair in state.

**SEC‑8 Do not expose SSH just because a node has a public IP. ⚠.** Directors/Concerto have public IPs for 443; that must not open 22 (§22). Controllers have public WAN IPs for IKE/ESP/VXLAN; that must not open management.

**SEC‑9 Disconnected/air‑gapped provenance. ⚠.** For secure/air‑gapped modes, image checksums/provenance and offline provider/module mirrors must be validated **outside** normal `apply` (image prep is a sibling workflow, §27); Terraform consumes verified references only.

---

## 8. Recommended terminology (conceptual model)

To be used consistently across all deliverables. Chosen to separate **logical intent** (profile) from **physical realization** (provider), per §38.

| Term | Definition (this project) |
|---|---|
| **Environment type** | The class of infrastructure target: AWS, Azure, GCP, OCI, KVM, Proxmox, VMware vSphere, Nutanix, OpenShift. Exactly **one** per root deployment (§3). |
| **Provider** | The OpenTofu/Terraform provider plugin implementing an environment type (e.g., `aws`, `azurerm`, `google`, `oci`, `vsphere`, `libvirt`, `proxmox`, `nutanix`, KubeVirt). |
| **Administrative boundary** | The single account/subscription/project/tenancy/vCenter/Proxmox‑env/Nutanix‑env that scopes one root deployment (§3). Exactly **one** per root deployment. |
| **Deployment (root deployment)** | One OpenTofu root configuration + state, bound to one environment type and one administrative boundary; may span many physical locations within that boundary. |
| **Logical site** | A profile‑defined placement group (e.g., `primary`, `secondary`, `tertiary`, `arbiter`). Provider‑neutral. |
| **Physical location** | The concrete provider place a logical site maps to (region/AZ/data center/cluster/host/storage domain/network location). |
| **Region** | Cloud region or, for on‑prem, a top‑level geographic grouping the user defines. |
| **Availability zone** | Cloud AZ; for virtualization, an equivalent independent‑failure grouping if the platform exposes one. |
| **Data center** | vSphere/Nutanix/Proxmox datacenter object, or a physical DC. |
| **Cluster** | Virtualization compute cluster (vSphere cluster, Proxmox cluster, Nutanix cluster, OpenShift cluster). *Distinct from a Versa "cluster" (Director/Concerto/Analytics application cluster).* Disambiguate as **infra‑cluster** vs **Versa‑cluster** where needed. |
| **Host** | A single hypervisor host. |
| **Failure domain** | The abstraction the profile uses to require independence between redundant members; maps to AZ / DC / cluster / host / power domain depending on provider. |
| **Component (type)** | Director, Director‑arbiter, Concerto, Concerto‑arbiter, Analytics, Service VNF, Controller, Hub Controller, VMS. |
| **Infrastructure role vs application role** | *Infra role* = how Terraform builds the VM (image, size, NICs, placement). *App role* = how Ansible configures it (e.g., a VOS image can be Controller **or** Hub Controller). Preserved in the handoff (§11). |
| **Personality (Analytics)** | analytics‑type / search‑type / log‑forwarder / (aggregator) / [standalone?]. |
| **Network role** | Management/Northbound, Control/Southbound, Replication (≈ Analytics southbound), WAN/Internet‑1, WAN/Internet‑2, LAN/service, DMZ/public‑Director. |
| **Ownership mode** | `create` / `use_existing` / `import` per reusable object (§4). |
| **Profile** | The version‑controlled logical topology definition (§14/§15). |
| **Handoff / manifest** | The non‑secret structured output(s) Terraform produces for Ansible + the human report (§35). |

---

## 9. Preliminary component & release matrix

**Legend:** counts marked *profile* are project/profile bounds (not product maxima). Version rule per C‑4/C‑5.

| Component | Underlying image/OS | Confirmed clustering / HA model | Preliminary count (source) | Interfaces (confirmed roles) | Version rule |
|---|---|---|---|---|---|
| **Versa Director** | Ubuntu‑18.04‑based (Director image); AMI/VHD/GCP/OCI/qcow2/OVA | **22.1:** 2‑node active/standby ✅ · **23.1:** Docker/Gluster/Kafka **P/S/arbiter cluster** ✅ | brief 1–5 🟠 (23.1 max unproven) | eth0 northbound(mgmt/443) + eth1 southbound; **+DMZ 3rd NIC if public** 🟡 | **= all DCA** ✅ |
| **Director arbiter** | same image, arbiter role | 23.1 cluster role ✅ (separate from Concerto arbiter) | 0–1 per Director cluster 🟠 | southbound (+mgmt) | = DCA |
| **Versa Concerto** | ISO or QCOW2 ✅ | **P/S/arbiter**, all‑primary or PSA; **≤9 (4P+4S+1A)** ✅ | brief 1–5 🟡 (raise to 9) | **2 NICs**: northbound(443) + cluster ✅ | **own track** ✅ |
| **Concerto arbiter** | same, arbiter role | separate role ✅ | 0–1 per Concerto cluster ✅ | as Concerto | own track |
| **Versa Analytics** | Ubuntu‑18.04‑based; AMI/VHD/GCP/OCI/qcow2 | Cluster of **analytics + search** (+ log‑forwarder, + aggregator) ✅; 4‑node recommended ✅ | brief 1–28 🟠 (counting model TBD) | eth0 northbound(443/REST) + eth1 southbound(cluster/replication) ✅ | **= all DCA** ✅ |
| **Analytics personalities** | — | analytics/search/log‑forwarder/**aggregator** ✅; "standalone" ⚪ | per profile | — | = DCA |
| **Service VNF** | VOS image | VOS pair 🟡 | brief 1–3 ⚪ | mgmt + service‑side + WAN (TBD) | VOS = DCA family? confirm |
| **Versa Controller** | **VOS** ✅ | **active/active pair** ✅ | brief 1–4 🟡 (profile bound only) | eth0 mgmt + southbound(control) + WAN(transport: 4790/500/4500) ✅ (**3 NICs**) | VOS = DCA ✅ |
| **Hub Controller** | **VOS** ✅ | pair; **+8 control‑plane cores** ✅ | brief 1–4 🟡 | **3‑ or 4‑NIC** mgmt/WAN1/[WAN2]/LAN 🟠 (indices TBD) | VOS = DCA ✅ |
| **VMS** | AMI/ISO/OVA/QCOW2 ✅; **Kubernetes** | **control + worker** nodes; K8s quorum 🟠 | brief 1–2 🟠 (min‑HA likely ≥3) | mgmt(8091) + traffic(443/1813) + southbound(1376/310x) ✅ | **own track (5.1.1+)** ✅ |

**Release‑applicability quick view:**

| Capability | 22.1 family | 23.1 family |
|---|---|---|
| Director HA | 2‑node active/standby (NCS 4566/4570 + PgSQL 5432); secure IPsec HA default from **22.1.4** ✅ | **Container cluster** P/S/arbiter (Swarm/Gluster/Kafka/PgSQL/IPsec); per‑node WebSSH from 23.1.2 ✅ |
| Director REST‑API peer ports (9182/9183) inbound between HA pair | from **22.1.4** ✅ | yes ✅ |
| VMS | 21.2.1+ (present) ✅ | present ✅ |
| Concerto compatibility | version‑matrix per Concerto release ⚪ (confirm exact 22.1↔Concerto pairing) | ⚪ (confirm exact 23.1↔Concerto pairing) |

---

## 10. Preliminary provider capability matrix

**Qualification** = whether **Versa** qualifies the platform (C‑15). **Priority** follows §1 with justification. **Provider plugin** is a *candidate* — final selection and version pinning are **deferred** per §7 (see §17).

| Env type | Versa‑qualified? | Candidate provider(s) | Native image type | Inter‑site connectivity TF can create | Notes / priority |
|---|---|---|---|---|---|
| **AWS** | ✅ Yes | `hashicorp/aws` (OpenTofu+TF) | **AMI** | VPC peering, **Transit Gateway**, Site‑to‑Site VPN; **Direct Connect** circuit must pre‑exist | **Priority 1** — qualified, richest API, marketplace AMIs, best for first end‑to‑end. |
| **KVM (libvirt)** | ✅ Yes | `dmacvicar/libvirt` (community) | **QCOW2** (virtio/e1000) | Overlay/bridges within host/cluster only; **DCI must pre‑exist** | **Priority 2** — qualified; validates the on‑prem/qcow2 path; confirm OpenTofu‑registry availability + maintenance. |
| **Proxmox** | ⚪ **Not on Versa qualified list** | `bpg/proxmox` (community) or `Telmate/proxmox` | QCOW2/raw import | Cluster networks only; DCI pre‑exists | **Priority 3 (per brief)** but **flag as community/unsupported‑by‑Versa** (D‑1). |
| **VMware vSphere/ESXi** | ✅ Yes (5.5–7.0) | `hashicorp/vsphere` | **OVA/OVF** | Port groups/NSX (if present); physical DCI pre‑exists | **Priority 4** — qualified; OVA path; large enterprise footprint. |
| **Azure** | ✅ Yes | `hashicorp/azurerm` | **VHD** (+ plan/marketplace) | VNet peering, VPN GW, Virtual WAN; **ExpressRoute** circuit pre‑exists | Cloud wave 2. |
| **GCP** | ✅ Yes | `hashicorp/google` | GCP image (qcow2‑derived) | VPC peering, Cloud VPN, **NCC**; **Interconnect** pre‑exists | Cloud wave 2. |
| **OCI** | ✅ Yes (instances added 2026‑06) | `oracle/oci` | OCI image | DRG, Remote Peering, VPN; **FastConnect** pre‑exists | Cloud wave 2. |
| **Nutanix (AHV)** | ⚪ **Not on Versa qualified list** | `nutanix/nutanix` | QCOW2/raw/OVA import | AHV networks only; DCI pre‑exists | **Flag community/unsupported** (D‑1). |
| **OpenShift / KubeVirt** | ⚪ **Not on Versa qualified list** | KubeVirt via `kubevirt`/`kubernetes` provider + CRDs | ContainerDisk/QCOW2 | Cluster CNI only; DCI pre‑exists | **Flag community/unsupported**; VM‑on‑K8s pattern differs most from all others — highest extension risk. |

**Recommended implementation order (justification for §39 Phase‑5):** **AWS → KVM → VMware vSphere → Azure → GCP → OCI**, then **(only if the user accepts unsupported status) Proxmox → Nutanix → OpenShift.** Rationale: lead with **Versa‑qualified** platforms that have the **cleanest native image story** and strongest provider APIs; defer the three **non‑qualified** virtualization targets so the common model is proven before absorbing their divergence. *(This reorders the brief's Proxmox‑before‑vSphere preference; see Q‑B4.)*

---

## 11. Preliminary image compatibility matrix

Formats per platform (C‑12/C‑15; VOS datasheet). **Exact filenames/checksums/marketplace IDs for 22.1 & 23.1 are ⚪ pending release docs.**

| Component | AWS | Azure | GCP | OCI | KVM | vSphere | Proxmox/Nutanix/OpenShift |
|---|---|---|---|---|---|---|---|
| **Director** | AMI ✅ | VHD ✅ | image ✅ | image ✅ | QCOW2 ✅ | OVA/OVF 🟡 | QCOW2/OVA import ⚪ (unsupported) |
| **Analytics** | AMI ✅ | VHD ✅ | image ✅ | image ✅ | QCOW2 ✅ | OVA/OVF 🟡 | as above ⚪ |
| **Controller / Hub / Service‑VNF (VOS)** | AMI ✅ | VHD ✅ | qcow2/image ✅ | image 🟡 | QCOW2 ✅ | OVA/OVF ✅ | as above ⚪ |
| **Concerto** | ⚪ (AMI? confirm) | ⚪ | ⚪ | ⚪ | **QCOW2** ✅ | **ISO/OVA** 🟡 | as above ⚪ |
| **VMS** | **AMI** ✅ | ⚪ (VHD? confirm) | ⚪ | ⚪ | **QCOW2** ✅ | **OVA** ✅ / **ISO** ✅ | as above ⚪ |

**Format‑priority for the project (§26):** existing provider‑native reference → AMI/cloud‑native → QCOW2 → OVA/OVF → ISO (only where fully automated install exists; e.g., VMS/Concerto ISO on bare metal is interactive). **Record for every component:** release family, exact image identifier/filename, version/build, format, checksum (when available); **warn** when metadata is missing; **never** assert cross‑component compatibility without authoritative validation (§8).

---

## 12. Preliminary network & interface matrix

Confirmed roles from C‑7/C‑8/C‑11/C‑12/C‑14 and D‑7. Interface **names** for Director/Analytics are `eth0/eth1`; VOS uses `eth0` + `vni-0/x`.

| Component | NIC | Role | Public? | Notes |
|---|---|---|---|---|
| **Director** | eth0 | Management/Northbound (GUI/REST **443**, sync in HA) | 443 yes; SSH no | ✅ |
| | eth1 | Control/Southbound (to Controller/Analytics/branch: 2022, 8443, 9182/9183) | no | ✅ |
| | eth2 (DMZ) | Public user access separated from sync **when Director is internet‑facing** | 443 | 🟠 confirm per 22.1/23.1 cloud design (D‑7) |
| **Analytics** | eth0 | Northbound (REST **443**, monitoring 8010/8020, SSH‑admin) | 443 yes; SSH no | ✅ |
| | eth1 | Southbound / **cluster+replication** (Cassandra 7000/7001/9042/9160, Solr 8983, ZooKeeper 2181/2888/3888, log ingest) | no | ✅ (this is the "Replication" role) |
| **Concerto** | nic1 | Northbound (portal **443**) | 443 yes | ✅ |
| | nic2 | Cluster (Swarm 2377/7946, overlay 4789, Gluster 24007, Kafka 9092+i/9192+i to Director/VMS) | no | ✅ |
| **Controller / Hub (VOS)** | eth0 | Management (2022/8443/22 from Director/southbound) | no | ✅ |
| | southbound | Control to Director/Analytics | no | ✅ |
| | `vni-0/0` | **WAN‑1** (IKE 500/4500, ESP, **VXLAN 4790**, cert 8080) | **yes (WAN)** | ✅ role; index per §12 🟠 |
| | `vni-0/1` | **WAN‑2 or LAN‑1** | WAN yes / LAN no | 🟠 |
| | `vni-0/2` | **LAN‑1** (only when vni‑0/1=WAN‑2) | no | 🟠 |
| **VMS** | mgmt | HTTPS **8091** (Director/Concerto), K8s control | limited | ✅ |
| | traffic | Ingress **443**, RADIUS **1813** | 443 yes | ✅ |
| | southbound | MessageServer **1376/3101/3102** | no | ✅ |

**Validation the input model must enforce (§17):** no duplicate IPs; no unsupported overlaps; valid gateways/subnets; **required interfaces present and correctly ordered**; no accidental public exposure; **no unsupported provider+interface combos** (e.g., SR‑IOV/PCI‑passthrough expectations from S‑02 on virtualization — VMXNET3 on vSphere, VirtIO on KVM; public cloud handles this automatically). **IPv4‑only** for V1; keep the data model IPv6‑extensible (don't bake `/32`‑vs‑`/128` assumptions, don't assume single‑family address fields). DNS/IPAM out of scope for V1.

---

## 13. Preliminary security‑flow matrix

Derived from S‑03 (release‑split). **Direction is relative to the destination component.** "Scope" is what §23 requires the IaC to restrict to (peer IPs / SGs), never internet‑open. Ports are **inbound to the Destination** unless noted. This is the starter for the §37 security‑flow deliverable.

| Src | Src net | Dst | Dst net | Proto | Port(s) | Purpose | Public/Private | Req/Opt |
|---|---|---|---|---|---|---|---|---|
| Admin/OSS/Internet | any | Director | Northbound | TCP | **443** | Director GUI/REST | **Public‑capable** | Required |
| Admin mgmt hosts | allowlist CIDR | Director | Northbound | TCP | **22** | SSH admin | **Private (allowlist)** | Opt (default off) |
| Analytics/Concerto/VMS/peer‑Dir | headend | Director | NB or SB | TCP | 9182, 9183 | REST API mesh | Private | Required |
| Director (peer) | southbound | Director (peer) | southbound | TCP / IP50+UDP | **22.1:** 4566,4570,5432 · **23.1:** 2377,4789,24007,49152:49200,9092+i,5432; **IKE/ESP 500,4500** | HA / cluster | **Private (peer IPs only)** | Required (HA) |
| Analytics | southbound | Director | southbound | TCP,UDP | 9182,9183 | Analytics→Director | Private | Required |
| Analytics | southbound | Director | NB/SB | TCP,UDP | 20514 | Alarms to Director | Private | Required |
| Internet/Users | any | Concerto | Northbound | TCP | **443** | Portal HTTPS | **Public‑capable** | Required |
| Director & VMS | headend | Concerto | — | TCP | 9092+i / 9192+i | Kafka clients | Private | Required |
| Concerto (peer) | cluster | Concerto (peer) | cluster | TCP,UDP,ESP | 2377,7946,4789,24007,111,49152 | Cluster/overlay/Gluster | **Private (cluster)** | Required (cluster) |
| Admin mgmt | allowlist | Concerto | — | TCP | 22 | SSH | Private (allowlist) | Opt |
| REST clients | Northbound | Analytics | Northbound | TCP | 443, 8443 | REST | Public‑capable/Private | Required |
| Monitoring | Northbound | Analytics | Northbound | TCP | 8010, 8020 | Health/stats | Private | Required |
| Analytics (peer) | southbound | Analytics (peer) | southbound | TCP | 7000,7001,7199,9042,9160,8983,2181,2888,3888 | Cassandra/Solr/ZK cluster+replication | **Private (cluster)** | Required (cluster) |
| VOS/collectors | southbound | Analytics | southbound | TCP/ICMP | user‑configurable + health | Log ingest | Private | Required |
| Director | southbound | Controller | eth0/southbound | TCP | 2022, 8443 | NETCONF/REST to VOS | Private | Required |
| Branch/hub/other VOS | WAN | Controller | WAN (`vni`) | UDP / IP50 / UDP | **4790** (VXLAN), ESP, **500/4500** (IKE) | SD‑WAN control/data | **Public (WAN)** | Required |
| Branch/CPE | WAN | Controller | WAN | TCP | 8080 | Certificate/ZTP | Public (WAN) | Required |
| Director & Concerto | mgmt | VMS control | mgmt | TCP | **8091** | VMS mgmt | Private | Required |
| SSE/traffic | any | VMS | traffic | TCP/UDP | **443**, **1813** (RADIUS) | Ingress/accounting | **Public‑capable** | Required |
| VMS (peer) | mgmt/inter | VMS (peer) | mgmt/inter | TCP | 6443,2379‑2380,10250,10256,10257,10259,30000‑32767 | K8s cluster | **Private (cluster)** | Required (cluster) |
| ADC/HA & internal | southbound | VMS | southbound | TCP | 1376,3101,3102 | MessageServer | Private | Required |
| All nodes | mgmt | NTP/DNS/SMTP | as configured | UDP/TCP | 123, 53, SMTP | Time/name/mail | Private/egress | Required/Opt |

**Public endpoints the security report must list prominently:** Director :443, Concerto :443, Analytics :443/:8443, VMS :443/:1813, Controller WAN (:4790/UDP, :500/:4500, :8080). **SSH (:22) is never public by default.**

---

## 14. Proposed sizing‑profile approach

**Principle:** V1 uses **static, catalog‑defined profiles** (no dynamic sizing from CPE/log‑rate/bandwidth/tenants — that's a future release per §15). Profiles are **provider‑neutral logical topologies**; the user only maps **logical sites/failure domains → physical locations** and cannot redesign the topology (§14).

**Recommended profile catalog format: a separate, schema‑validated catalog (JSON/YAML documents validated by JSON Schema), consumed by OpenTofu via `jsondecode()`/`yamldecode()`.** Rationale vs the §15 options:

- **Native HCL data structures** — good IDE support, but validation is limited to `variable validation`/`check` blocks and harder to test independently of a plan.
- **Generated Terraform data** — couples profiles to code; discourages non‑TF review; rejected (violates §15 "don't duplicate resource code").
- **JSON profile documents** — machine‑friendly, but less human‑readable for reviewers.
- **✅ Separate schema‑validated catalog (recommended)** — profiles authored in YAML/JSON, validated by a **published JSON Schema** in CI (independent of any provider), diff‑reviewable by a TF/OpenTofu engineer, and testable without cloud credentials. OpenTofu ingests the validated document. This best satisfies §15 (version‑controlled, provider‑neutral, automated validation + testing) and §16 (custom profiles share the schema).

**Profile schema fields (superset of §14/§15, grounded in confirmed facts):** `name`, `version`, `description`, `release_applicability` (22.1 / 23.1, with **DCA‑equality rule** baked in and Concerto/VMS as independent), `provider_restrictions` (e.g., mark profiles that assume Versa‑qualified platforms), `components[]` (type, count, **infra_role**, **app_role**, sizing_ref, storage_ref), `analytics{personalities[], counts, aggregator}`, `logical_sites[]`, `failure_domain_requirements`, `network_requirements[]` (roles + CIDR expectations + public/private), `interface_requirements` (per‑component NIC roles/order), `public_endpoints[]`, `overrides_allowed[]`, `custom` flag, and `validation` block. **Sizing references** should point to the **S‑02 tiers** (250 / 500 / 1000 / 2500 / 3500 CPE and 5K/10K/20K) so profiles inherit Versa's own CPU/RAM/NIC/storage numbers rather than inventing them.

**Recommended starter profiles (to be refined with the user before implementation — explicitly *not* claimed Versa‑approved unless a Versa doc confirms the exact topology):**

| Profile | Sites | Components (logical) | Intended tier | Notes |
|---|---|---|---|---|
| `lab-single-site` | 1 (`primary`) | 1×Director, 1×Analytics(standalone/all‑in‑one), 1×Controller, [1×Concerto] | ≤250 CPE lab | Non‑HA; smallest footprint; ideal first end‑to‑end (AWS/KVM). |
| `prod-ha-single-site` | 1 (`primary`) + fault domains | 2×Director (pair or 23.1 P/S/arb), 4×Analytics (2 analytics+2 search), 2×Controller (A/A), [Concerto 3‑node], [VMS] | 500–2500 CPE | Anti‑affinity across failure domains within one site. |
| `prod-ha-dual-site` | 2 (`primary`,`secondary`) + `arbiter` | Directors + arbiter split across sites; Analytics cluster spanning sites; Controllers per site; Concerto PSA | 1000–3500 CPE | Requires inter‑site connectivity (§18/§19); arbiter site for quorum. |
| `custom` | user‑defined | user‑defined via schema | any | **Marked custom**; must pass structural/provider validation; **acknowledgment required**; **no "Versa‑approved" language** (§16). |

**The plan/report must render, before apply:** resolved topology, logical→physical mapping, component counts/roles, Analytics personalities, interface assignments, created vs reused networks, public endpoints, security rules, image selections, sizing/storage, inter‑site connectivity ownership, Ansible path, protected‑from‑destruction resources (§36).

---

## 15. Assumptions (assumptions register — starter)

Each is a working assumption to be confirmed; none is authoritative.

| ID | Assumption | Basis | Risk if wrong |
|---|---|---|---|
| A‑1 | Public Versa docs used here are representative of 22.1/23.1 except where the doc is release‑split. | S‑02/S‑03 recency | Some behavior differs by exact SR; mitigated by tagging. |
| A‑2 | DCA version‑equality is enforced; Concerto & VMS versions are independent‑but‑compatible. | C‑4/C‑5 | If a stricter Concerto↔DCA matrix exists, validation must add it (Q‑B2). |
| A‑3 | 23.1 Director is a container cluster (Swarm/Gluster/Kafka) with P/S/arbiter; 22.1 is 2‑node A/S. | C‑9/C‑10 | Very high confidence; low risk. |
| A‑4 | Analytics "Replication" = southbound (eth1) intercluster traffic; no separate NIC assumed unless a profile requires it. | C‑8, D‑6 | A profile needing a dedicated replication segment would add a NIC (data‑model already role‑based). |
| A‑5 | Controllers/Hubs are 3‑NIC (mgmt/southbound/WAN); Hubs optionally 4‑NIC (2×WAN). | C‑6, V‑11/12 | Exact `vni` indices may differ per image (Q‑B5). |
| A‑6 | Proxmox/Nutanix/OpenShift are **not** Versa‑qualified; if in scope, they're "community/unsupported." | C‑15, D‑1 | Central scoping decision (Q‑B4). |
| A‑7 | Bootstrap uses an **injected** secret (SSH key preferred; `versa123` only where an image requires it), rotated by Ansible immediately. | C‑16, §25 | Per‑component defaults vary (Q‑B6). |
| A‑8 | Terraform must **not** perform Versa app config; `terraform-provider-versadirector` is out of scope (Ansible domain). | §6, S‑15 | If the user wants any app‑config in TF, that's a boundary change (Q‑B7). |
| A‑9 | Public‑facing Director may need a DMZ (3rd) interface. | D‑7 | Affects public‑443 profiles' NIC counts. |
| A‑10 | OpenTofu is the engine; provider versions **not** pinned yet. | §7 | Version research pending (§17). |
| A‑11 | Image conversion/prep lives in a **sibling workflow**, not a TF module; TF consumes verified references. | §26/§27 | Hidden conversion inside `apply` would violate the brief. |

---

## 16. Blocking questions (block architecture and/or implementation)

For each: **why it matters · blocks arch? · blocks impl? · recommended default · risk of that default.**

**Q‑B1 — What are the authoritative 23.1 Director cluster maximum and the exact arbiter rules?** *(brief §9 "4+arbiter")*
- Why: Sets Director profile ceilings and failure‑domain math for the single most‑changed component.
- Blocks arch: **Yes** (large‑HA Director topology). Blocks impl: Partial (small profiles unaffected).
- Recommended default: Support **1P+1S+1A** for 23.1 and **2‑node** for 22.1; treat >3‑node Director clusters as **out of V1** until confirmed.
- Risk: A customer wanting a larger single Director cluster is unsupported in V1 (mitigated by multi‑pair scaling).

**Q‑B2 — What is the exact Concerto↔DCA (and VMS↔DCA) compatibility matrix for 22.1 and 23.1?** *(§8)*
- Why: DCA‑equality is confirmed, but Concerto/VMS pairings are gated. Validation must reject known‑bad combos (e.g., Concerto 10.1.1 with DCA 21.1.1 is explicitly unsupported).
- Blocks arch: Partial (validation design). Blocks impl: **Yes** (can't code the compatibility check without the matrix).
- Recommended default: Enforce **DCA‑equality**; for Concerto/VMS, **warn** (advisory) rather than block until the authoritative matrix is provided.
- Risk: An invalid Concerto/VMS pairing passes provisioning but fails Ansible config (acceptable per §8, but should be minimized).

**Q‑B3 — Which exact images (filenames/build/format/checksum) and marketplace/gallery listings exist for 22.1 and 23.1 per component per provider?** *(§8/§26)*
- Why: The whole image‑selection/validation/handoff depends on it; marketplace copy/redistribution terms affect air‑gapped prep.
- Blocks arch: No. Blocks impl: **Yes** for the first real deployment.
- Recommended default: Build the model to **accept user‑supplied image references** (AMI ID / VHD URI / image name / qcow2 path + checksum) and **warn on missing metadata**; ship **no** hardcoded IDs.
- Risk: Users must supply IDs manually in V1 (acceptable; avoids stale/incorrect baked‑in IDs).

**Q‑B4 — Are Proxmox, Nutanix AHV, and OpenShift/KubeVirt in scope despite not being Versa‑qualified? If so, do you accept "community/unsupported‑by‑Versa" labeling and de‑prioritization behind vSphere?** *(§1/§10, D‑1)*
- Why: Determines provider roadmap, testing burden, and the priority reorder recommended in §10.
- Blocks arch: **Yes** (module/provider strategy). Blocks impl: **Yes** (which providers to build).
- Recommended default: **Keep them as future/optional**, build **AWS→KVM→vSphere** first, and **mark them unsupported** with explicit acknowledgment (mirrors §16 custom‑profile handling).
- Risk: A stakeholder expecting Proxmox‑first (per the brief's ordering) is deferred; mitigated by clear justification.

**Q‑B5 — What is the authoritative interface layout (names + indices) for ordinary Controllers, Hub Controllers, and Service VNFs per 22.1/23.1 VOS image?** *(§12)*
- Why: Interface ordering is a **blocking validation** (§17/§36); wrong `vni` mapping breaks bootstrap and Ansible.
- Blocks arch: Partial. Blocks impl: **Yes** (VOS provisioning).
- Recommended default: Implement the brief's 3/4‑NIC Hub model and the 3‑NIC Controller model, **parameterized**, and gate on confirmation before GA.
- Risk: Index mismatch requires a data‑model tweak (low, since roles are already abstracted).

**Q‑B6 — What is the definitive bootstrap credential contract per component/release (which images accept SSH‑key injection vs password‑only; which require `versa123`; which support cloud‑init/user‑data)?** *(§25)*
- Why: Determines the bootstrap mechanism per provider/image and the secure‑mode prohibition on default passwords.
- Blocks arch: Partial (secret‑handling design is stable regardless). Blocks impl: **Yes** (per‑image bootstrap).
- Recommended default: **Prefer SSH‑key injection via cloud‑init/user‑data where supported; fall back to injected password only where the image requires it; mark secure/FIPS/STIG profiles to prohibit default‑password auth; require Ansible rotation.**
- Risk: Some images may not support key injection, forcing password bootstrap (still injected/rotated).

**Q‑B7 — Confirm the Terraform/Ansible boundary for the "gray‑area" activities below.** *(§6)* The following could belong to either side; **please ratify** (recommended owner in brackets):
- Director HA **enablement** (`vnmsha`/cluster formation) — **[Ansible]** (app‑layer).
- Concerto/Analytics **cluster formation** — **[Ansible]**.
- **Default‑credential rotation** — **[Ansible]** (immediately post‑bootstrap).
- **Secure Mode / FIPS enablement** — **[Ansible]**; TF only ensures it isn't *violated*.
- **TLS certificate attachment** on public endpoints/load balancers — **[Terraform]** if a provider LB/cert resource is used; **[Ansible]** for app‑internal certs. **Please decide** whether V1 provisions cloud LBs + ACM/Key Vault/Cert‑Manager certs, or leaves all certs to Ansible.
- **Public‑endpoint publishing** (direct IP vs 1:1 NAT vs LB/VIP) — **[Terraform]** (infra), but the **choice** per component needs your input (Q‑B8).
- **DNS records** — out of V1 scope (§17); confirm.
- Why: These determine module boundaries and the handoff contract. Blocks arch: **Yes**. Blocks impl: Partial.
- Recommended default: As bracketed above (infra‑only in TF; all Versa app config in Ansible). Risk: If you want certs/LB in TF, that expands V1 provider work.

**Q‑B8 — For Director/Concerto public HTTPS, do you want per‑node public endpoints, or a load balancer / VIP / single active‑node endpoint per site? And should V1 create LBs, health checks, WAF, DDoS, rate‑limiting, or leave those out?** *(§20/§21)*
- Why: Changes topology (public IP per node vs one LB), security‑group design, and cert handling.
- Blocks arch: **Yes**. Blocks impl: **Yes** (whether to build LB resources).
- Recommended default: **Direct public IP per node for 443 in V1**, LB/WAF/DDoS/rate‑limiting **optional (documented as recommendations, not built)**; keep the mechanism field in the manifest so LB can be added later.
- Risk: Direct‑IP designs scale less elegantly and expose more endpoints; mitigated by clear reporting and future LB support. *(Note: a public Director likely also needs the DMZ interface per D‑7.)*

**Q‑B9 — Remote state backend of record per environment, and state‑separation strategy.** *(§29)*
- Why: Production requires locked, encrypted, access‑controlled remote state; the split (per‑deployment vs per‑site vs shared‑infra‑vs‑VMs) affects blast radius.
- Blocks arch: **Yes**. Blocks impl: **Yes** (backend config).
- Recommended default: **S3+DynamoDB (AWS), azurerm blob (Azure), GCS (GCP), OCI Object Storage (OCI); on‑prem/air‑gapped → OpenTofu's HTTP/`pg`/local‑encrypted backend or MinIO**; **state split per deployment**, with **shared‑infra separated from Versa‑VM state** where it reduces risk.
- Risk: Over‑splitting adds orchestration overhead; under‑splitting increases blast radius. Confirm per‑org policy.

---

## 17. Questions that can be deferred (do not block Phase 3 start)

For each: why it matters · blocks arch? · blocks impl? · default · risk.

**Q‑D1 — Exact OpenTofu minimum/tested version and Terraform compatible range, and per‑provider version pins.** *(§7)* — Blocks arch: No. Blocks impl: **Eventually yes** (before first release). Default: **pin during Phase 3/4 after compatibility testing**; target current stable OpenTofu, document a Terraform range, generate lock files, and note any engine‑specific behavior. Risk: none if deferred to just before implementation (the brief forbids premature pinning).

**Q‑D2 — Automated `import` and bulk discovery per provider.** *(§4/§33)* — Blocks arch: No (ownership‑mode field designed in now). Blocks impl: No for V1. Default: **document manual import; ship `create`/`use_existing` only.** Risk: none; extensible later.

**Q‑D3 — Analytics aggregator inclusion and multi‑cluster/aggregator topologies.** *(§10)* — Blocks arch: No. Blocks impl: Not for small/medium profiles. Default: **support single‑cluster now; add aggregator/multi‑cluster in a later profile.** Risk: very large deployments deferred.

**Q‑D4 — YAML deployment manifest in addition to JSON + Ansible inventory.** *(§35)* — Blocks arch: No. Default: **produce JSON manifest + Ansible inventory + human report; add YAML if Ansible side prefers it.** Risk: none.

**Q‑D5 — CI system and policy‑as‑code (e.g., plan policy gates, OPA/Conftest).** *(§36)* — Blocks arch: No. Default: **schema validation + `tofu validate`/`plan` in CI first; add policy gates in Phase 6.** Risk: none.

**Q‑D6 — Snapshot/backup automation for destructive‑change protection.** *(§31)* — Blocks arch: No. Default: **lifecycle `prevent_destroy` + explicit destroy/replace flags + confirmation variables now; provider snapshots optional later.** Risk: manual snapshot discipline until automated.

**Q‑D7 — Naming/label/tag standard.** *(§38)* — Blocks arch: No. Default: **adopt a `deployment/site/role/component` tagging convention** (define in Phase 3). Risk: none.

**Q‑D8 — Offline documentation/dependency‑manifest packaging for air‑gap.** *(§28)* — Blocks arch: No. Default: **provider/module/image mirrors + offline docs bundle in Phase 6.** Risk: none for connected V1.

**Q‑D9 — Inter‑site connectivity creation depth per provider.** *(§19)* — Blocks arch: Partly (design the ownership field now). Blocks impl: Only for multi‑site profiles. Default: **create cloud‑native peering/VPN/TGW/DRG where the API allows; require physical DCI (DX/ExpressRoute/Interconnect/FastConnect) and all virtualization‑underlay to pre‑exist; record connectivity owner in the report.** Risk: multi‑site on‑prem needs pre‑existing DCI (expected).

---

## 18. Recommended next decisions

In priority order, these unblock Phase 3 (architecture):

1. **Ratify the DCA version‑equality correction (D‑2)** and the two‑tier version rule (DCA equal; Concerto/VMS independent). *This changes the core validation model and should be settled first.*
2. **Decide provider scope & order (Q‑B4):** confirm **AWS → KVM → vSphere** first and the **"community/unsupported"** treatment (with de‑prioritization) of **Proxmox/Nutanix/OpenShift**. *Determines the entire module/provider strategy.*
3. **Confirm the Terraform/Ansible boundary (Q‑B7)** and the **public‑endpoint/LB/cert decisions (Q‑B8, D‑7)**. *Determines module boundaries, the handoff contract, and whether V1 builds LB/cert resources.*
4. **Adopt the profile‑catalog approach (§14):** approve the **separate schema‑validated catalog** and the **starter profiles**, and agree profiles inherit **S‑02 sizing tiers** rather than inventing numbers.
5. **Settle state & secrets (Q‑B9, §30):** backend of record per environment, state‑separation strategy, and the secret‑injection mechanism (SSH‑key‑first, injected‑password fallback, immediate Ansible rotation, sensitive‑marked, excluded from handoff/reports/logs).
6. **Commission the gated‑docs confirmations (Q‑B1/B2/B3/B5/B6):** obtain from the authenticated Versa portal / release notes / a Versa SE: 23.1 Director cluster max + arbiter rules; Concerto/VMS↔DCA compatibility matrix; exact image identifiers/formats/checksums/marketplace listings; VOS interface layouts; per‑component bootstrap credential contract. *These are the items this research could not verify and that block first real implementation.*
7. **Approve the terminology (§8)** so all subsequent deliverables (registers and matrices in §37) use one vocabulary.

Once decisions 1–5 are made and 6 is at least in motion, Phase 3 (architecture proposal) can proceed with **AWS** as the first end‑to‑end target using the `lab-single-site` profile.

---

### Appendix A — Deliverable readiness map (§37)

What this document already seeds vs. what remains for later phases:

| §37 deliverable | Seeded here | Remaining |
|---|---|---|
| Requirements spec, terminology, source/decision/assumptions registers | §2–§8, §15, §4 | Formalize decision register after §18 answers |
| Release compatibility / component validation matrices | §9 | Fill Concerto/VMS↔DCA (Q‑B2) |
| Provider capability / account‑boundary matrices | §10, §8 | Confirm provider versions (Q‑D1) |
| Image compatibility matrix | §11 | Exact IDs/checksums (Q‑B3) |
| Network & interface matrix | §12 | VOS indices (Q‑B5), DMZ (D‑7) |
| Security‑flow matrix | §13 | Extend as profiles/providers land |
| Sizing profiles / custom‑profile schema | §14 | Author schema + profiles in Phase 3 |
| Input/output/handoff schema, validation rules | §14, §12 (validation) | Define in Phase 3 |
| State/secret/lifecycle guidance, disconnected support | §7 (SEC), §16/§17 | Detail in Phase 3/6 |

*End of Phase 1 & 2 deliverable. No Terraform/OpenTofu code, module hierarchy, or provider implementation is included, per §40.*
