"""BR-04 interface layout checks (mirrors modules/core/topology-resolver)."""
from __future__ import annotations

INTERFACE_LAYOUTS = {
    "controller": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "vni-0/0", "role": "CTRL"},
        {"pos": 2, "name": "vni-0/1", "role": "WAN1"},
    ],
    "hub_controller_three_if": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "vni-0/0", "role": "WAN1"},
        {"pos": 2, "name": "vni-0/1", "role": "LAN1"},
    ],
    "hub_controller_four_if": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "vni-0/0", "role": "WAN1"},
        {"pos": 2, "name": "vni-0/1", "role": "WAN2"},
        {"pos": 3, "name": "vni-0/2", "role": "LAN1"},
    ],
    "service_vnf": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "vni-0/0", "role": "CTRL"},
        {"pos": 2, "name": "vni-0/1", "role": "WAN1"},
    ],
    "sase_gateway": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "vni-0/0", "role": "WAN1"},
        {"pos": 3, "name": "vni-0/1", "role": "LAN1"},
    ],
    "vms": [
        {"pos": 0, "name": "eth0", "role": "MGMT"},
        {"pos": 1, "name": "eth1", "role": "CTRL"},
    ],
}

LAN_ROLES = frozenset({"LAN1", "LAN2"})


def expected_layout(node: dict) -> list[dict]:
    ctype = node.get("component_type")
    app_role = node.get("app_role")
    if app_role == "controller" or ctype == "controller":
        return INTERFACE_LAYOUTS["controller"]
    if ctype == "service_vnf":
        return INTERFACE_LAYOUTS["service_vnf"]
    if ctype == "sase_gateway" or app_role == "sase_gateway":
        return INTERFACE_LAYOUTS["sase_gateway"]
    if ctype == "vms" or app_role == "vms":
        return INTERFACE_LAYOUTS["vms"]
    if ctype == "hub_controller":
        ifaces = node.get("interfaces") or []
        if len(ifaces) == 4:
            return INTERFACE_LAYOUTS["hub_controller_four_if"]
        return INTERFACE_LAYOUTS["hub_controller_three_if"]
    return []


def br04_violations(node: dict) -> list[str]:
    violations: list[str] = []
    nid = node.get("id", "?")
    ifaces = sorted(node.get("interfaces") or [], key=lambda i: i.get("pos", 0))
    expected = expected_layout(node)
    if not expected:
        return violations

    for exp in expected:
        pos = exp["pos"]
        matches = [i for i in ifaces if i.get("pos") == pos]
        if len(matches) != 1:
            violations.append(f"pos {pos} on {nid}")
            continue
        iface = matches[0]
        if iface.get("role") != exp["role"] or iface.get("name") != exp["name"]:
            violations.append(f"pos {pos} on {nid}")

    # Hub: vni-0/2 only when vni-0/1 is WAN2 (DR-7 four-IF rule)
    if node.get("component_type") == "hub_controller":
        by_name = {i.get("name"): i for i in ifaces}
        vni01 = by_name.get("vni-0/1")
        if by_name.get("vni-0/2") and vni01 and vni01.get("role") in LAN_ROLES:
            violations.append(f"hub vni-0/2 present while vni-0/1 is LAN on {nid}")

    # DR-14: Service VNF must not carry LAN roles
    if node.get("component_type") == "service_vnf":
        for iface in ifaces:
            if iface.get("role") in LAN_ROLES:
                violations.append(f"service_vnf LAN role on {nid}")

    return violations


def node_br04_ok(node: dict) -> bool:
    return len(br04_violations(node)) == 0
