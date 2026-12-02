# Versa Headend Deployment Report — {{deployment.name}}

> Rendered from `resolved` before apply, and refreshed from `provisioned` after apply.
> Placeholders use `{{ }}`; `{{#each}} … {{/each}}` denotes repetition; `{{#if}} … {{/if}}` denotes conditionals.
> This report is **non-secret** — it never contains passwords, keys, tokens, or provider credentials (§35, SEC‑5).

---

## 1. Summary

| Field | Value |
|---|---|
| Deployment | {{deployment.name}} |
| Environment type | {{deployment.environment_type}} |
| Administrative boundary | {{deployment.admin_boundary_ref}} |
| Profile | {{deployment.profile.name}} v{{deployment.profile.version}} |
| Release family | {{deployment.release_family}} |
| FIPS mode | {{deployment.fips_mode}} |
| Generated at | {{generated_at}} |
| Phase | {{phase}}  <!-- "plan-preview" or "post-apply" --> |

{{#if deployment.profile.custom}}
> ⚠️ **CUSTOM PROFILE.** This topology is user-defined and **is not a Versa-validated design**. The infrastructure code has validated known technical constraints only; it makes **no** claim of Versa support, approval, or certification. {{custom_profile_warning}}
{{/if}}

---

## 2. Logical topology

{{#each sites}}
- **Site `{{logical}}`** — failure domain `{{failure_domain}}`
{{/each}}

Component summary:

| Component | Role | Personality | Count | Site | Cluster / role |
|---|---|---|---|---|---|
{{#each component_summary}}
| {{component_type}} | {{app_role}} | {{analytics_personality}} | {{count}} | {{site}} | {{cluster_id}} / {{cluster_role}} |
{{/each}}

<!-- Validation reminder (enforced upstream, shown for the reviewer):
     Release 23.1 only. Director ≤4 members + ≤1 arbiter; Concerto 13.1 ≤9 (4P+4S+1A);
     Analytics ≤4 analytics + ≤2 search + ≤8 log-forwarders per site, ≤2 sites (≤28 total);
     VMS 1 (lab) or ≥3 (HA). -->

---

## 3. Logical → physical placement

| Logical site | Failure domain | Region | Zone | Data center | Cluster | Host |
|---|---|---|---|---|---|---|
{{#each sites}}
| {{logical}} | {{failure_domain}} | {{physical.region}} | {{physical.zone}} | {{physical.datacenter}} | {{physical.cluster}} | {{physical.host}} |
{{/each}}

**Anti-affinity check:** {{anti_affinity_status}} — redundant cluster members are placed in distinct failure domains (BR‑07).

---

## 4. Node placement & interfaces

{{#each nodes}}
### {{id}} — {{component_type}} ({{app_role}}){{#if arbiter}} · arbiter{{/if}}
- Site `{{site}}` / failure domain `{{failure_domain}}` · Cluster `{{cluster.id}}` role `{{cluster.role}}`
- Sizing: {{sizing.cpu}} vCPU / {{sizing.memory_gb}} GB · Storage: {{#each sizing.storage}}{{name}}={{gb}}GB {{/each}}
- Image: `{{image_ref.identifier}}` ({{image_ref.format}}, {{image_ref.version}}, {{image_ref.release_family}}){{#if image_ref.fips}} · **FIPS**{{/if}}{{#unless image_ref.checksum}} · ⚠️ checksum missing{{/unless}}

| Pos | Interface | VOS idx | Role | Network | Address | Public |
|---|---|---|---|---|---|---|
{{#each interfaces}}
| {{pos}} | {{name}} | {{vos_index}} | {{role}} | {{network}} | {{#if static_ip}}{{static_ip}}{{else}}{{address_mode}}{{/if}} | {{public}} |
{{/each}}
{{/each}}

---

## 5. Networks

| Role | Site | Ownership | CIDR / existing ref | Public |
|---|---|---|---|---|
{{#each networks}}
| {{role}} | {{site}} | **{{ownership}}** | {{#if cidr}}{{cidr}}{{else}}{{existing_ref}}{{/if}} | {{public}} |
{{/each}}

> Reused (`use_existing`) networks are never re-CIDR'd, re-routed, or readdressed (§5). Child resources are created only where explicitly permitted.

---

## 6. ⚠️ Public endpoints (review carefully)

| Node | Interface | Public IP | Port | Mechanism |
|---|---|---|---|---|
{{#each public_endpoints}}
| {{node}} | {{interface}} | {{public_ip}} | **{{port}}/tcp** | {{mechanism}} |
{{/each}}

**These endpoints are reachable from any IPv4 source on TCP/443 only.** This does **not** open SSH, other management ports, internal headend ports, WAN interfaces, or IPv6.

**Public SSH (TCP/22):** {{#if admin_access.ssh_public_enabled}}**ENABLED** — allowed from: {{#each admin_access.admin_cidrs}}`{{this}}` {{/each}}{{else}}disabled (default){{/if}}

---

## 7. Security flow matrix (applied)

| Source | Src net | Destination | Dst net | Proto | Ports | Dir | Purpose | Scope | Req |
|---|---|---|---|---|---|---|---|---|---|
{{#each security_flows}}
| {{src_component}} | {{src_net}} | {{dst_component}} | {{dst_net}} | {{proto}} | {{ports}} | {{direction}} | {{purpose}} | {{#if public}}public{{else}}private{{/if}} | {{required}} |
{{/each}}

> Broad internal headend communication is restricted to identified headend CIDRs / security groups — never unrestricted internet access (§23).

---

## 8. Inter-site connectivity

| Type | Identifier | Owner |
|---|---|---|
{{#each connectivity}}
| {{type}} | {{id}} | **{{owner}}** |
{{/each}}

> `owner`: `this_deployment` (created here), `pre_existing` (referenced), or `external_platform`. Virtualization providers generally cannot create physical/WAN underlay — that must pre-exist (§19).

---

## 9. Ansible handoff

| Field | Value |
|---|---|
| Access path | `{{ansible_access.path}}` |
| Primary Director | {{ansible_access.primary_director}} ({{ansible_access.primary_director_mgmt_address}}) |
| SSH username | `{{ansible_access.ssh_username}}`  <!-- password supplied to Ansible out-of-band; never in this report --> |
| Runner source CIDRs | {{#each ansible_access.runner_source_cidrs}}`{{this}}` {{/each}} |
| Reachable only via primary Director | {{#each ansible_access.components_reachable_only_via_primary_director}}{{this}} {{/each}} |
| Bastion / proxy | {{ansible_access.bastion_or_proxy}} |

---

## 10. Ownership & destruction protection

| Resource | Ownership mode | Protected from destroy |
|---|---|---|
{{#each managed_resources}}
| {{name}} | {{ownership_mode}} | {{prevent_destroy}} |
{{/each}}

> Versa nodes and critical supporting infrastructure carry `prevent_destroy` by default. Intentional replace/remove/destroy requires the corresponding explicit flag and follows `docs/lifecycle.md` (§31).

---

## 11. Advisory notices

{{#each advisories}}
- **{{id}}** — {{message}}
{{/each}}

<!-- Typical advisories: AR-01 DCA version mismatch (recorded, not blocking, per DR-2);
     AR-02 inter-site reachability not provable pre-deploy; AR-03 custom-profile notice;
     AR-04 missing image checksum/metadata. Warnings are NOT a substitute for blocking rules. -->

---

*Infrastructure drift, Versa configuration drift, cluster health, and Ansible configuration status are distinct concerns (§32); this report covers infrastructure only.*
