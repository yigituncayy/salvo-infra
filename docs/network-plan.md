# Network plan

## Names

| Item | Value | Why |
|---|---|---|
| Internal DNS domain | `salvo.internal` | ICANN reserved `.internal` for private use in 2024, so it can never clash with a public domain. See [ADR-0001](decisions/0001-internal-domain.md). |
| Active Directory domain (stage 3) | `corp.salvo.internal`, NetBIOS name `SALVO` | AD lives in a subdomain, so other systems can keep using `salvo.internal` |
| Proxmox host | `pve.salvo.internal` | |

## Physical and outer network (today)

Underlay: Proxmox VE runs nested on VMware Workstation (single host, VT-x passthrough).

| Network | Subnet | Notes |
|---|---|---|
| VMware NAT (VMnet8) | `192.168.123.0/24` | `.1` host adapter, `.2` NAT gateway and DNS forwarder, `.254` VMware DHCP |
| `vmbr0` on Proxmox | same subnet | Proxmox management: `pve` = `192.168.123.10` |

Underlay address ranges: `.1`-`.9` network infrastructure (gateways, firewalls), `.10`-`.19` hypervisors,
`.20`-`.99` servers, `.128`-`.254` VMware DHCP.

## Internal networks (vmbr1)

`vmbr1` is a VLAN-aware Linux bridge with **no physical port**: Salvo's internal switch.
A VM NIC with a VLAN tag behaves like an access port; a NIC with no tag is a trunk (OPNsense, stage 2).
OPNsense (fw01) is the gateway of every VLAN, at `.1`.

| VLAN | Name | Subnet | What lives there |
|---|---|---|---|
| 10 | MGMT | 10.10.10.0/24 | management: ops01, switches, netlab |
| 20 | SERVERS | 10.10.20.0/24 | AD/DNS/DHCP, file server, internal apps |
| 30 | USERS | 10.10.30.0/24 | Windows client |
| 50 | K8S | 10.10.50.0/24 | Kubernetes nodes and service IPs |
| 60 | MONITOR | 10.10.60.0/24 | Prometheus, Grafana, SIEM |
| 66 | LAB-ATTACK | 10.10.66.0/24 | Kali |
| 70 | BRANCH-ANK | 10.20.70.0/24 | "Ankara branch" behind a second firewall (stage 6) |
| 100 | DMZ | 10.10.100.0/24 | mail gateway, reverse proxy |
| - | VPN-ADMIN | 10.10.99.0/24 | WireGuard tunnel network for administrators (not a VLAN); fw01 `.1`, peers from `.10` |

## Address assignments

| Host | VM ID | Addresses | Role |
|---|---|---|---|
| pve | - | 192.168.123.10/24, gw .2 | Proxmox VE 9.2 hypervisor |
| fw01 | 101 | WAN vtnet0 192.168.123.3/24 gw .2; LAN trunk vtnet1: 10.10.10.1, 10.10.20.1, 10.10.30.1, 10.10.100.1 | OPNsense edge firewall, gateway of every VLAN |
| ops01 | 100 | 10.10.10.20/24 (VLAN 10), gw and DNS 10.10.10.1 | IaC control node |
| test01 | 200 | 10.10.10.30/24 (VLAN 10), gw and DNS 10.10.10.1 | Reference VM, Terraform-managed, disposable |
| test02 | 201 | DHCP (VLAN 30) | Policy test VM, Terraform-managed, disposable |
| ubuntu-2404-template | 9000 | - | Cloud-init template |

## VM ID scheme

| Range | Use |
|---|---|
| 100-199 | Core and management (ops01 = 100, fw01 = 101) |
| 200-299 | Tests and short-lived VMs |
| 9000-9999 | Templates |

## Diagram

```mermaid
flowchart TB
  ws["Admin workstation"]
  subgraph underlay["Underlay 192.168.123.0/24"]
    gw["NAT gateway .2"]
    pve["pve .10<br/>Proxmox VE 9.2"]
  end
  fw01["fw01: OPNsense<br/>WAN .3 · WireGuard · NAT · zone rules"]
  subgraph vmbr1["vmbr1: VLAN-aware bridge, no uplink"]
    v10["VLAN 10 MGMT 10.10.10.0/24<br/>ops01 .20, test01 .30"]
    v20["VLAN 20 SERVERS 10.10.20.0/24"]
    v30["VLAN 30 USERS 10.10.30.0/24"]
    v100["VLAN 100 DMZ 10.10.100.0/24"]
  end
  ws -- "WireGuard, UDP 51820" --> fw01
  ws -- "SSH, HTTPS 8006" --> pve
  fw01 --- gw
  fw01 -- "Proxmox API from ops01" --> pve
  fw01 -- "802.1Q trunk" --- vmbr1
```

Every guest reaches the underlay and the internet through fw01 only. Administrators enter over WireGuard (10.10.99.0/24).
