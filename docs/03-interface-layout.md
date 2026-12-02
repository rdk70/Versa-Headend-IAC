# VOS & headend interface layouts (RATIFIED — DR-7 / DR-12 / DR-14)

> Authoritative interface layouts. Ratified in Phase 2 (decision register DR-7, DR-12, DR-14 in
> `01-requirements-rev2.md`). Interface **Pos order is a blocking validation (BR-04)**.
> Layout is selected by **application role**, not by image — Controller, Hub Controller, and
> Service VNF share one VOS image but differ in vni→role mapping.
> Layouts are for release **23.1** (Director, Analytics, Controller), Concerto **13.1**, and VMS **5.3**.
> This file supersedes the pre-ratification capture template previously stored here.

## VOS roles

### Ordinary Controller (3 NICs)
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | SSH 22, NETCONF 2022, REST 8443 from Director |
| 1 | `vni-0/0` | 0/0 | CTRL | Private        | control to Director/Analytics/headend |
| 2 | `vni-0/1` | 0/1 | WAN1 | Public-capable | VXLAN 4790, IKE 500/4500, ESP, cert 8080 |

### Hub Controller — 3-interface layout
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | management |
| 1 | `vni-0/0` | 0/0 | WAN1 | Public-capable | WAN 1 |
| 3 | `vni-0/1` | 0/1 | LAN1 | Private        | ≥1 LAN required |

### Hub Controller — 4-interface layout
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | management |
| 1 | `vni-0/0` | 0/0 | WAN1 | Public-capable | WAN 1 |
| 2 | `vni-0/1` | 0/1 | WAN2 | Public-capable | WAN 2 (4-IF layout only) |
| 3 | `vni-0/2` | 0/2 | LAN1 | Private        | required when vni-0/1 = WAN2 |

### SASE Gateway — 3-interface layout
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | management |
| 1 | `vni-0/0` | 0/0 | WAN1 | Public-capable | WAN 1 |
| 3 | `vni-0/1` | 0/1 | LAN1 | Private        | ≥1 LAN required |

**Hub rule set:** `eth0`=MGMT always; `vni-0/0`=WAN1 always; `vni-0/1`=WAN2 **or** LAN1;
`vni-0/2` present **only** when `vni-0/1`=WAN2; ≥1 LAN required; 1–2 WAN allowed.

### Service VNF (3 NICs — same ordering as ordinary Controller; no LAN, per DR-14)
| Pos | Interface | VOS idx | Role | Exposure |
|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private |
| 1 | `vni-0/0` | 0/0 | CTRL | Private |
| 2 | `vni-0/1` | 0/1 | WAN1 | Public-capable |

## Non-VOS roles (from Versa docs; see requirements rev2 §12)

### Director
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | `eth0` | MGMT | 443 public-capable; SSH private |
| 1 | `eth1` | CTRL | Private |
| 2 | `eth2` | DMZ  | Optional hardening for internet-facing Director; **not default** in V1 |

### Analytics
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | `eth0` | MGMT      | 443/8443 public-capable; SSH private |
| 1 | `eth1` | CTRL/REPL | Private (cluster + replication + log ingest) |

### Concerto
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | nic1 | MGMT | 443 public-capable; SSH private |
| 1 | nic2 | CTRL | Private (cluster) |

### VMS (1 node lab / ≥3 HA, per DR-15)
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | mgmt       | MGMT         | 8091 from Director/Concerto; K8s control |
| 1 | southbound | CTRL         | Private (MessageServer 1376/3101/3102) |
