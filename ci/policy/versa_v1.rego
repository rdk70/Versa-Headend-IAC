package main

import rego.v1

# Phase 6 policy-as-code (Conftest / OPA) — Terraform/OpenTofu plan JSON.
# Usage: tofu show -json plan.out | conftest test -p ci/policy -
#
# Enforces V1 non-negotiables visible in a plan: no LBs, no bootstrap passwords
# in planned attributes. Local-state is enforced by root module design (no
# backend blocks) — see ci/policy/tf_files.rego for HCL file checks.

forbidden_lb_types := {
	"aws_lb",
	"aws_alb",
	"aws_elb",
	"aws_lb_listener",
	"aws_lb_target_group",
	"azurerm_lb",
	"azurerm_lb_rule",
	"azurerm_lb_backend_address_pool",
	"google_compute_forwarding_rule",
	"google_compute_backend_service",
	"google_compute_url_map",
	"oci_load_balancer",
	"oci_load_balancer_backend",
}

bootstrap_password_needles := {
	"versa123",
	"versa@n3twork5sjc",
}

deny contains msg if {
	some i
	rc := input.resource_changes[i]
	forbidden_lb_types[rc.type]
	msg := sprintf("V1 forbids load balancers / publish proxies (found %s); use direct_ip only", [rc.type])
}

deny contains msg if {
	some i
	rc := input.resource_changes[i]
	after := rc.change.after
	after != null
	hay := lower(sprintf("%v", after))
	some needle
	bootstrap_password_needles[needle]
	contains(hay, needle)
	msg := sprintf("Bootstrap password must never appear in planned attributes (%s)", [rc.address])
}

deny contains msg if {
	some i
	rc := input.resource_changes[i]
	after := rc.change.after_unknown
	after != null
	hay := lower(sprintf("%v", after))
	some needle
	bootstrap_password_needles[needle]
	contains(hay, needle)
	msg := sprintf("Bootstrap password must never appear in planned attributes (%s)", [rc.address])
}

# Reject world-open SSH ingress when CIDRs are present in security group rules.
deny contains msg if {
	some i
	rc := input.resource_changes[i]
	rc.type == "aws_security_group"
	after := rc.change.after
	after != null
	some j
	rule := after.ingress[j]
	rule.to_port == 22
	some k
	rule.cidr_blocks[k] == "0.0.0.0/0"
	msg := sprintf("SSH must not allow 0.0.0.0/0 (%s)", [rc.address])
}

deny contains msg if {
	some i
	rc := input.resource_changes[i]
	rc.type == "aws_vpc_security_group_ingress_rule"
	after := rc.change.after
	after != null
	after.from_port == 22
	after.cidr_ipv4 == "0.0.0.0/0"
	msg := sprintf("SSH must not allow 0.0.0.0/0 (%s)", [rc.address])
}
