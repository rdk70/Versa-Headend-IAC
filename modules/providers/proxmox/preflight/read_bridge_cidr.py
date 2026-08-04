#!/usr/bin/env python3
"""Read a Proxmox node interface IPv4/CIDR for OpenTofu external data.

stdin JSON:  endpoint, node, iface, username, insecure
stdout JSON: address, network, prefix, missing_address  (all strings)

Password from env only (never query — external query is stored in state):
  PROXMOX_VE_PASSWORD or TF_VAR_proxmox_password
"""
from __future__ import annotations

import ipaddress
import json
import os
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request


def _fail(msg: str) -> None:
    # external provider shows stderr; still emit valid empty JSON on stdout
    print(msg, file=sys.stderr)
    sys.exit(1)


def _iface_to_network(data: dict) -> tuple[str, str, str, bool]:
    """Return (address_cidr, network_cidr, prefix, missing)."""
    raw = data.get("cidr") or data.get("cidr6")
    if raw:
        iface = ipaddress.ip_interface(raw)
        if isinstance(iface, ipaddress.IPv6Interface):
            return str(iface), str(iface.network), str(iface.network.prefixlen), False
        return str(iface), str(iface.network), str(iface.network.prefixlen), False

    addr = data.get("address")
    mask = data.get("netmask")
    if addr and mask:
        # netmask may be dotted or prefix length
        if str(mask).isdigit():
            iface = ipaddress.ip_interface(f"{addr}/{mask}")
        else:
            net = ipaddress.IPv4Network(f"{addr}/{mask}", strict=False)
            iface = ipaddress.ip_interface(f"{addr}/{net.prefixlen}")
        return str(iface), str(iface.network), str(iface.network.prefixlen), False

    return "", "", "", True


def main() -> None:
    query = json.load(sys.stdin)
    endpoint = str(query["endpoint"]).rstrip("/")
    node = str(query["node"])
    iface = str(query["iface"])
    username = str(query.get("username") or "root@pam")
    insecure = str(query.get("insecure", "true")).lower() in ("1", "true", "yes")

    password = os.environ.get("PROXMOX_VE_PASSWORD") or os.environ.get("TF_VAR_proxmox_password")
    if not password:
        _fail("PROXMOX_VE_PASSWORD or TF_VAR_proxmox_password must be set for bridge CIDR preflight")

    ctx = ssl._create_unverified_context() if insecure else None

    ticket_body = urllib.parse.urlencode(
        {"username": username, "password": password}
    ).encode()
    ticket_req = urllib.request.Request(
        f"{endpoint}/api2/json/access/ticket",
        data=ticket_body,
        method="POST",
    )
    try:
        with urllib.request.urlopen(ticket_req, context=ctx, timeout=30) as resp:
            ticket_data = json.load(resp)["data"]
    except urllib.error.HTTPError as e:
        _fail(f"Proxmox auth failed: HTTP {e.code}")
    except Exception as e:  # noqa: BLE001
        _fail(f"Proxmox auth failed: {e}")

    ticket = ticket_data["ticket"]
    csrf = ticket_data["CSRFPreventionToken"]

    net_url = (
        f"{endpoint}/api2/json/nodes/{urllib.parse.quote(node)}"
        f"/network/{urllib.parse.quote(iface)}"
    )
    net_req = urllib.request.Request(
        net_url,
        headers={
            "Cookie": f"PVEAuthCookie={ticket}",
            "CSRFPreventionToken": csrf,
        },
    )
    try:
        with urllib.request.urlopen(net_req, context=ctx, timeout=30) as resp:
            iface_data = json.load(resp)["data"]
    except urllib.error.HTTPError as e:
        _fail(f"Proxmox interface '{iface}' on node '{node}' not readable: HTTP {e.code}")
    except Exception as e:  # noqa: BLE001
        _fail(f"Proxmox interface read failed: {e}")

    address, network, prefix, missing = _iface_to_network(iface_data)
    json.dump(
        {
            "address": address,
            "network": network,
            "prefix": prefix,
            "missing_address": "true" if missing else "false",
        },
        sys.stdout,
    )


if __name__ == "__main__":
    main()
