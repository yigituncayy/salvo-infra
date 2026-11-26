# Runbook 01: Proxmox VE host baseline

| | |
|---|---|
| Host | `pve.salvo.internal` (192.168.123.10) |
| Platform | Proxmox VE 9.2, Debian 13 (trixie), kernel 7.0.x-pve |
| Storage | `local` (dir), `local-lvm` (LVM-thin) |
| Operator | named admin with sudo ([runbook 06](06-ssh-hardening.md)) |

## 1. Repositories

Enterprise repositories are disabled (no subscription); updates come from `pve-no-subscription`.

| File | State |
|---|---|
| `pve-enterprise.sources` | `Enabled: false` |
| `ceph.sources` | `Enabled: false` |
| `debian.sources` | enabled |
| `proxmox.sources` | enabled, content below |

```
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
```

```bash
sudo apt update && sudo apt full-upgrade
sudo reboot
```

**Verify:** `pveversion -v`, `uname -r`, `grep -H "Enabled\|URIs" /etc/apt/sources.list.d/*.sources`.

## 2. Node identity

The FQDN must be consistent in both locations. `pvecm updatecerts` derives the node certificate's FQDN from the node name and the
**`search` domain in `/etc/resolv.conf`**, not from `/etc/hosts`.

| File | Required content |
|---|---|
| `/etc/hosts` | `192.168.123.10  pve.salvo.internal  pve` |
| `/etc/resolv.conf` | `search salvo.internal`, `nameserver 192.168.123.2` |

**Verify:** `hostname -f` returns `pve.salvo.internal`; certificate check in [runbook 05](05-tls-trust.md).

## 3. vmbr1: internal VLAN-aware bridge

Appended to `/etc/network/interfaces` (backup taken first):

```
auto vmbr1
iface vmbr1 inet manual
        bridge-ports none
        bridge-stp off
        bridge-fd 0
        bridge-vlan-aware yes
        bridge-vids 2-4094
```

- No uplink and no host IP: the hypervisor has no presence in the tenant VLANs; L3 for every VLAN is the firewall (stage 2).
- VLAN-aware: guest NICs with `tag=N` are access ports; an untagged guest NIC is a trunk (firewall uplink).

```bash
sudo ifreload -a
ip -d link show vmbr1 | grep -o 'vlan_filtering 1'
bridge vlan show
```

**Rollback:** restore the backup of `/etc/network/interfaces`, `sudo ifreload -a`.
