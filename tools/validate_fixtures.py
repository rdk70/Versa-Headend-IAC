#!/usr/bin/env python3
"""Validate fixture documents against repo JSON Schemas.

Usage:  python tools/validate_fixtures.py
Requires: pip install jsonschema pyyaml
"""
from __future__ import annotations

import json
import os
import sys

try:
    import yaml
except ImportError:
    sys.exit("Missing dependency: pip install pyyaml")

try:
    from jsonschema import Draft202012Validator
except ImportError:
    sys.exit("Missing dependency: pip install jsonschema")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Allow importing tools.br04_layout when running as script
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)

from tools.br04_layout import br04_violations, node_br04_ok


def load_json(path: str):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def load_yaml(path: str):
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def validate(instance, schema_path: str, label: str) -> bool:
    schema = load_json(schema_path)
    validator = Draft202012Validator(schema)
    errors = sorted(validator.iter_errors(instance), key=lambda e: list(e.path))
    if errors:
        print(f"FAIL  {label}")
        for err in errors[:10]:
            path = ".".join(str(p) for p in err.path) or "(root)"
            print(f"       {path}: {err.message}")
        return False
    print(f"OK    {label}")
    return True


def validate_br04_cases() -> bool:
    path = os.path.join(ROOT, "tests", "br04", "cases.json")
    if not os.path.isfile(path):
        print(f"FAIL  missing {path}")
        return False
    cases = load_json(path)
    ok = True
    for case in cases:
        cid = case["id"]
        expect_ok = case["expect_ok"]
        node = case["node"]
        got_ok = node_br04_ok(node)
        label = f"tests/br04/{cid} (BR-04 expect {'pass' if expect_ok else 'fail'})"
        if got_ok == expect_ok:
            print(f"OK    {label}")
        else:
            ok = False
            detail = br04_violations(node) if not got_ok else "unexpected pass"
            print(f"FAIL  {label} — {detail}")
    return ok


def validate_br04_lab_fixture() -> bool:
    """Controller node in canonical lab resolved fixture must match ratified layout."""
    path = os.path.join(ROOT, "tests", "contract", "fixtures", "lab-single-site.resolved.json")
    doc = load_json(path)
    ctrl = next(n for n in doc["nodes"] if n["component_type"] == "controller")
    label = "tests/contract/fixtures/lab-single-site.resolved.json (controller BR-04)"
    if node_br04_ok(ctrl):
        print(f"OK    {label}")
        return True
    print(f"FAIL  {label} — {br04_violations(ctrl)}")
    return False


def main() -> int:
    ok = True

    ok &= validate_br04_cases()
    ok &= validate_br04_lab_fixture()

    profile = load_yaml(os.path.join(ROOT, "profiles", "catalog", "lab-single-site.yaml"))
    ok &= validate(
        profile,
        os.path.join(ROOT, "profiles", "schema", "profile.schema.json"),
        "profiles/catalog/lab-single-site.yaml",
    )

    ha_profile = load_yaml(
        os.path.join(ROOT, "profiles", "catalog", "prod-ha-single-site.yaml")
    )
    ok &= validate(
        ha_profile,
        os.path.join(ROOT, "profiles", "schema", "profile.schema.json"),
        "profiles/catalog/prod-ha-single-site.yaml",
    )

    caps = load_json(os.path.join(ROOT, "modules", "providers", "aws", "capabilities.json"))
    ok &= validate(
        caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/aws/capabilities.json",
    )

    kvm_caps = load_json(os.path.join(ROOT, "modules", "providers", "kvm", "capabilities.json"))
    ok &= validate(
        kvm_caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/kvm/capabilities.json",
    )

    proxmox_caps = load_json(
        os.path.join(ROOT, "modules", "providers", "proxmox", "capabilities.json")
    )
    ok &= validate(
        proxmox_caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/proxmox/capabilities.json",
    )

    example = load_json(
        os.path.join(ROOT, "examples", "aws-lab-single-site", "terraform.tfvars.json")
    )
    # Strip root-only extras not in input schema
    input_doc = {
        k: v
        for k, v in example.items()
        if k not in ("aws_region", "vpc_cidr", "aws_profile")
    }
    ok &= validate(
        input_doc,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/aws-lab-single-site/terraform.tfvars.json (input fields)",
    )

    ha_example = load_json(
        os.path.join(ROOT, "examples", "aws-prod-ha-single-site", "terraform.tfvars.json")
    )
    ha_input = {
        k: v
        for k, v in ha_example.items()
        if k not in ("aws_region", "vpc_cidr", "aws_profile")
    }
    ok &= validate(
        ha_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/aws-prod-ha-single-site/terraform.tfvars.json (input fields)",
    )

    kvm_example = load_json(
        os.path.join(ROOT, "examples", "kvm-lab-single-site", "terraform.tfvars.json")
    )
    kvm_input = {
        k: v for k, v in kvm_example.items() if k not in ("libvirt_uri", "libvirt_pool")
    }
    ok &= validate(
        kvm_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/kvm-lab-single-site/terraform.tfvars.json (input fields)",
    )

    pve_example = load_json(
        os.path.join(ROOT, "examples", "proxmox-lab-single-site", "terraform.tfvars.json")
    )
    pve_strip = (
        "proxmox_endpoint",
        "proxmox_insecure",
        "proxmox_username",
        "proxmox_node",
        "proxmox_datastore",
        "proxmox_ssh_username",
        "vm_id_base",
        "proxmox_disk_gb",
    )
    pve_input = {k: v for k, v in pve_example.items() if k not in pve_strip}
    ok &= validate(
        pve_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/proxmox-lab-single-site/terraform.tfvars.json (input fields)",
    )

    azure_example = load_json(
        os.path.join(ROOT, "examples", "azure-lab-single-site", "terraform.tfvars.json")
    )
    azure_strip = (
        "vnet_cidr",
        "azure_resource_group_name",
        "azure_subscription_id",
    )
    azure_input = {k: v for k, v in azure_example.items() if k not in azure_strip}
    ok &= validate(
        azure_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/azure-lab-single-site/terraform.tfvars.json (input fields)",
    )

    azure_caps = load_json(
        os.path.join(ROOT, "modules", "providers", "azure", "capabilities.json")
    )
    ok &= validate(
        azure_caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/azure/capabilities.json",
    )

    gcp_caps = load_json(
        os.path.join(ROOT, "modules", "providers", "gcp", "capabilities.json")
    )
    ok &= validate(
        gcp_caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/gcp/capabilities.json",
    )

    oci_caps = load_json(
        os.path.join(ROOT, "modules", "providers", "oci", "capabilities.json")
    )
    ok &= validate(
        oci_caps,
        os.path.join(ROOT, "schemas", "capabilities.schema.json"),
        "modules/providers/oci/capabilities.json",
    )

    gcp_example = load_json(
        os.path.join(ROOT, "examples", "gcp-lab-single-site", "terraform.tfvars.json")
    )
    gcp_input = {
        k: v for k, v in gcp_example.items() if k not in ("vpc_cidr", "gcp_project_id")
    }
    ok &= validate(
        gcp_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/gcp-lab-single-site/terraform.tfvars.json (input fields)",
    )

    oci_example = load_json(
        os.path.join(ROOT, "examples", "oci-lab-single-site", "terraform.tfvars.json")
    )
    oci_input = {
        k: v
        for k, v in oci_example.items()
        if k not in ("vcn_cidr", "oci_compartment_id")
    }
    ok &= validate(
        oci_input,
        os.path.join(ROOT, "schemas", "input.schema.json"),
        "examples/oci-lab-single-site/terraform.tfvars.json (input fields)",
    )

    for env, caps_rel, example_rel, strip in (
        (
            "vsphere",
            "modules/providers/vsphere/capabilities.json",
            "examples/vsphere-lab-single-site/terraform.tfvars.json",
            (
                "vsphere_datacenter",
                "vsphere_cluster",
                "vsphere_datastore",
                "vsphere_folder",
                "vsphere_resource_pool",
                "vsphere_insecure",
            ),
        ),
        (
            "nutanix",
            "modules/providers/nutanix/capabilities.json",
            "examples/nutanix-lab-single-site/terraform.tfvars.json",
            (
                "nutanix_endpoint",
                "nutanix_cluster_uuid",
                "nutanix_subnet_vlan_base",
                "nutanix_insecure",
                "nutanix_username",
                "nutanix_password",
            ),
        ),
        (
            "openshift",
            "modules/providers/openshift/capabilities.json",
            "examples/openshift-lab-single-site/terraform.tfvars.json",
            (
                "openshift_namespace",
                "openshift_storage_class",
                "kubeconfig_path",
            ),
        ),
    ):
        caps = load_json(os.path.join(ROOT, caps_rel.replace("/", os.sep)))
        ok &= validate(
            caps,
            os.path.join(ROOT, "schemas", "capabilities.schema.json"),
            caps_rel,
        )
        example = load_json(os.path.join(ROOT, example_rel.replace("/", os.sep)))
        inp = {k: v for k, v in example.items() if k not in strip}
        ok &= validate(
            inp,
            os.path.join(ROOT, "schemas", "input.schema.json"),
            f"{example_rel} (input fields)",
        )

    # Contract fixtures
    fixtures_dir = os.path.join(ROOT, "tests", "contract", "fixtures")
    if os.path.isdir(fixtures_dir):
        for name in sorted(os.listdir(fixtures_dir)):
            path = os.path.join(fixtures_dir, name)
            if name.endswith(".resolved.json"):
                ok &= validate(load_json(path), os.path.join(ROOT, "schemas", "resolved.schema.json"), f"tests/contract/fixtures/{name}")
            elif name.endswith(".provisioned.json"):
                ok &= validate(load_json(path), os.path.join(ROOT, "schemas", "provisioned.schema.json"), f"tests/contract/fixtures/{name}")
            elif name.endswith(".manifest.json"):
                ok &= validate(load_json(path), os.path.join(ROOT, "schemas", "manifest.schema.json"), f"tests/contract/fixtures/{name}")

    print("\nAll fixtures valid." if ok else "\nFIXTURE VALIDATION FAILED.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
