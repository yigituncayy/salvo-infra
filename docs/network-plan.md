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
OPNsense becomes the gateway of every VLAN in stage 2. Until then the VLANs have no gateway.

| VLAN | Name | Subnet | What lives there |
|---|---|---|---|
| 10 | MGMT | 10.10.10.0/24 | management: ops01, switches, netlab |
| 20 | SERVERS | 10.10.20.0/24 | AD/DNS/DHCP, file server, internal apps |
| 30 | USERS | 10.10.30.0/24 | Windows client |
| 40 | DMZ | 10.10.40.0/24 | mail gateway, reverse proxy |
| 50 | K8S | 10.10.50.0/24 | Kubernetes nodes and service IPs |
| 60 | MONITOR | 10.10.60.0/24 | Prometheus, Grafana, SIEM |
| 66 | LAB-ATTACK | 10.10.66.0/24 | Kali |
| 70 | BRANCH-ANK | 10.20.70.0/24 | "Ankara branch" behind a second firewall (stage 6) |
| - | VPN-ADMIN | 10.10.99.0/24 | WireGuard tunnel network for administrators (not a VLAN); fw01 `.1`, peers from `.10` |

## Address assignments

| Host | VM ID | Addresses | Role |
|---|---|---|---|
| pve | - | 192.168.123.10/24, gw .2 | Proxmox VE 9.2 hypervisor |
| fw01 | 101 | WAN vtnet0 192.168.123.3/24 gw .2; LAN trunk vtnet1, VLAN 10 `10.10.10.1/24` | OPNsense edge firewall, gateway of every VLAN |
| ops01 | 100 | eth0 192.168.123.20/24 gw .2; eth1 10.10.10.20/24 (VLAN 10) | Bastion and IaC control node |
| test01 | 200 | 10.10.10.30/24 (VLAN 10), no gateway | Reference VM, Terraform-managed, disposable |
| ubuntu-2404-template | 9000 | - | Cloud-init template |

## VM ID scheme

| Range | Use |
|---|---|
| 100-199 | Core and management (ops01 = 100) |
| 200-299 | Tests and short-lived VMs |
| 9000-9999 | Templates |

## Diagram

```mermaid
flowchart TB
  laptop["Admin workstation"]
  subgraph nat["VMware NAT 192.168.123.0/24"]
    gw["NAT gateway .2"]
    pve["pve .10<br/>Proxmox VE 9.2"]
    ops01["ops01 .20<br/>bastion + IaC control node"]
  end
  subgraph vmbr1["vmbr1: VLAN-aware bridge, no uplink"]
    v10["VLAN 10 MGMT 10.10.10.0/24<br/>ops01 .20, test01 .30"]
  end
  laptop -- "SSH (keys only)" --> ops01
  laptop -- "SSH, HTTPS 8006" --> pve
  ops01 -- "Proxmox API, HTTPS 8006, API token" --> pve
  ops01 --- v10
  laptop -. "SSH via ProxyJump ops01" .-> v10
```

ops01 is dual-homed until the firewall routes VLAN 10 (R-02, [risk register](risk-register.md)).
