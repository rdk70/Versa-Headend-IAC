package main

import rego.v1

# Static checks for OpenTofu/Terraform HCL files (Conftest file input).
# Usage: conftest test -p ci/policy roots/**/*.tf modules/**/*.tf
#
# When Conftest parses .tf via the hcl2 parser, `input` is the decoded body.

deny contains msg if {
	input.terraform[_].backend
	msg := "V1 requires local state only — remove terraform.backend blocks"
}
