# Runbook 08: fw01, OPNsense edge firewall (VM 101)

> Status: stage 2 in progress. Built: VM, installation, admin VPN, hardening, guest agent. Next: VLANs, DHCP, NAT and rules, managed with Ansible.

fw01 is the default gateway, NAT edge, DHCP server and inter-VLAN policy point for all Salvo VLANs.
The VM is defined in Terraform; OPNsense itself is installed from the verified vendor ISO, as there is no cloud image.

| Item | Value |
|---|---|
| VM ID / name | 101 / `fw01`, pool `salvo` |
| Resources | 2 vCPU (`host`), 2 GiB RAM, 20 GiB disk on `local-lvm` (virtio-scsi-single, discard, SSD emulation) |
| net0 → `vtnet0` | `vmbr0`, WAN, `192.168.123.3/24`, gateway `192.168.123.2` |
| net1 → `vtnet1` | `vmbr1`, no VLAN tag: 802.1Q trunk; one VLAN interface per Salvo VLAN |
| VLAN gateways | `.1` in every VLAN, e.g. `10.10.10.1` |
| Management | GUI and SSH on VLAN 10 only; never on WAN |
| Boot | `startup: order=1,up=30`; boots before every other guest |

## 1. Installation media

Image: `OPNsense-26.7-dvd-amd64.iso`. Downloaded on pve as an unprivileged user, verified, then promoted to storage `local`.

Release folder files: `OPNsense-<ver>-dvd-amd64.iso.bz2`, `…-dvd-amd64.iso.sig` (signature over the **unpacked** ISO),
`OPNsense-<ver>-checksums-amd64.sha256` with `….sha256.sig`, and the release key `OPNsense-<ver>.pub`.
The release key is fetched from two independent mirrors.

```bash
VER=26.7
M2=https://mirror.ams1.nl.leaseweb.net/opnsense/releases/$VER
M3=https://mirror.dns-root.de/opnsense/releases/$VER
mkdir -p ~/downloads/opnsense && cd ~/downloads/opnsense

wget -4 -c "$M2/OPNsense-$VER-dvd-amd64.iso.bz2"
wget -4 "$M2/OPNsense-$VER-dvd-amd64.iso.sig"
wget -4 "$M2/OPNsense-$VER-checksums-amd64.sha256"
wget -4 "$M2/OPNsense-$VER-checksums-amd64.sha256.sig"
wget -4 -O key-mirror2.pub "$M2/OPNsense-$VER.pub"
wget -4 -O key-mirror1.pub "$M3/OPNsense-$VER.pub"
```

Chain of trust, every link must pass:

```bash
stat -c %s OPNsense-$VER-dvd-amd64.iso.bz2                       # size announced by the server
cmp key-mirror1.pub key-mirror2.pub && echo "KEYS MATCH"          # key identical from two sources

openssl base64 -d -in OPNsense-$VER-checksums-amd64.sha256.sig -out sums.sig.bin
openssl dgst -sha256 -verify key-mirror2.pub -signature sums.sig.bin OPNsense-$VER-checksums-amd64.sha256   # Verified OK
sha256sum -c --ignore-missing OPNsense-$VER-checksums-amd64.sha256                                         # ...iso.bz2: OK

bunzip2 -k OPNsense-$VER-dvd-amd64.iso.bz2
openssl base64 -d -in OPNsense-$VER-dvd-amd64.iso.sig -out iso.sig.bin
openssl dgst -sha256 -verify key-mirror2.pub -signature iso.sig.bin OPNsense-$VER-dvd-amd64.iso             # Verified OK

sudo install -m 644 OPNsense-$VER-dvd-amd64.iso /var/lib/vz/template/iso/
sudo pvesm list local --content iso
```

The volume ID `local:iso/OPNsense-26.7-dvd-amd64.iso` is resolved by pve; the control node only passes the identifier through the API.
The token reads it through `Datastore.Audit` on `/storage/local`.

## 2. VM definition (Terraform)

Prerequisite: `TF-Network` on `/sdn/zones/localnetwork/vmbr0` ([ADR-0007](../decisions/0007-terraform-access-to-wan-bridge.md), R-08).

`terraform/envs/lab/vm_fw01.tf`:

```hcl
# Edge firewall. OPNsense installed manually from ISO (runbook 08).
# WAN on vmbr0 is permitted only for firewalls: ADR-0007, R-08.
resource "proxmox_virtual_environment_vm" "fw01" {
  name        = "fw01"
  description = "Salvo edge firewall (OPNsense). Managed by Terraform."
  node_name   = "pve"
  vm_id       = 101
  pool_id     = "salvo"
  tags        = ["terraform", "firewall", "edge"]

  on_boot         = true
  keyboard_layout = "tr"

  # Boot order is host behaviour (Sys.Modify on /): set by the platform admin
  # on pve (runbook 08), not by automation. Terraform must not fight it.
  lifecycle {
    ignore_changes = [startup]
  }

  operating_system {
    type = "other"
  }

  agent {
    enabled = false
  }

  cpu {
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = 2048
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 20
    discard      = "on"
    ssd          = true
  }

  cdrom {
    file_id   = "local:iso/OPNsense-26.7-dvd-amd64.iso"
    interface = "ide2"
  }

  boot_order = ["scsi0", "ide2"]

  # net0 -> vtnet0 -> WAN
  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  # net1 -> vtnet1 -> LAN trunk: no vlan_id, carries all VLANs tagged
  network_device {
    bridge = "vmbr1"
    model  = "virtio"
  }
}
```

| Setting | Rationale |
|---|---|
| no `clone`, no `initialization` | appliance; installed from vendor media, no cloud-init |
| `agent.enabled = false` | the provider waits for agent-reported addresses; enabled once `os-qemu-guest-agent` is installed |
| `boot_order = ["scsi0","ide2"]` | the empty disk is not bootable, so the installer boots; after installation the disk boots without a config change |
| NIC order | net0/net1 map to `vtnet0`/`vtnet1`; used for interface assignment at the console |
| `ignore_changes = [startup]` | see section 2.1 |
| `keyboard_layout = "tr"` | the console (noVNC) translates keys with this map; it must match the guest console keymap (Turkish, set in the installer). A mismatch corrupts every non-letter character typed at the console, including passwords set during installation. |

### 2.1 Platform constraints found during provisioning

**Boot order requires `Sys.Modify` on `/`.** `qemu-server` treats `startup` as host behaviour: setting it requires
`Sys.Modify` on the root path in addition to `VM.Config.Options`. The token is not granted this. Boot order is owned by the
platform admin and excluded from Terraform:

```bash
sudo qm set 101 --startup order=1,up=30
```

**Tags on create are checked against `/vms/<id>`, not the pool.** `assert_tag_permissions` (`PVE/GuestHelpers.pm`) calls
`check_vm_perm($authuser, $vmid, undef, ['VM.Config.Options'])` before the new VM is written and added to its pool, so a token
whose rights come from `/pool/salvo` cannot create a VM **from scratch** with tags (`403 … /vms/101, VM.Config.Options`).
Clones are unaffected; tag changes on existing pool members succeed.

Procedure for VMs created from scratch:

1. apply with the `tags` line commented out;
2. set the boot order on pve (above);
3. restore the `tags` line; the plan must show only `~ tags` (`0 to add, 1 to change, 0 to destroy`); apply;
4. `terraform plan` → `No changes.`

Rejected alternatives: `VM.Config.Options` on `/vms` (would expose the control node), pre-created ACLs on `/vms/<id>`
(permission sprawl that outlives pool membership).

### 2.2 Verification

```bash
sudo qm config 101
```

Expected: `net0: virtio=…,bridge=vmbr0`, `net1: virtio=…,bridge=vmbr1` (no `tag=`), `ide2: local:iso/OPNsense-26.7-dvd-amd64.iso,media=cdrom`,
`boot: order=scsi0;ide2`, `startup: order=1,up=30`, `tags: edge;firewall;terraform`.

## 3. Installation

Console via noVNC. Keyboard: VM layer and guest keymap both Turkish before any credential is typed.

1. Live media login `installer` (vendor default), keymap Turkish, **Install (UFS)** on `da0`.
   UFS rather than ZFS: rollback is provided by hypervisor snapshots before upgrades; RAM stays available for IDS.
2. Root password from the password manager; `root` is break-glass only.
3. Reboot; the disk boots (boot order `scsi0` before `ide2`).

If a credential was set under mismatched layouts: in the still-open session, align the guest to the VM layer (`kbdmap` → US),
reset root (console option 3), power off, set `keyboard_layout = "tr"`, start. The password is stored as characters, so it
remains valid under any consistent layout pair.

### 3.1 Interface assignment (console option 1)

| Prompt | Answer |
|---|---|
| LAGGs | no |
| VLANs | yes: parent `vtnet1`, tag `10` → `vtnet1_vlan10` |
| WAN | `vtnet0` |
| LAN | `vtnet1_vlan10` (not the untagged parent; the native VLAN is unused) |

### 3.2 Addressing (console option 2)

| Interface | IPv4 | Gateway | Other |
|---|---|---|---|
| LAN `vtnet1_vlan10` | `10.10.10.1/24` | none (a LAN never has an upstream gateway) | DHCP server off; HTTPS GUI; new self-signed GUI certificate (R-09) |
| WAN `vtnet0` | `192.168.123.3/24` | `192.168.123.2` | gateway used as DNS; no DHCP server |

WAN addresses are changed from the console only: changing the address of the interface a session runs through cuts the session.

### 3.3 Verification

| Test | Expected |
|---|---|
| console option 7: `192.168.123.2`, `1.1.1.1` | replies: WAN, default route, upstream |
| ops01: `ping 10.10.10.1`, `ip neigh show 10.10.10.1` | replies; MAC `bc:24:11:f7:ed:ef` (vtnet1): trunk and tagging end to end |
| pve: `ping 192.168.123.3` / `ip neigh show 192.168.123.3` | no reply (WAN denies inbound ICMP), ARP `bc:24:11:be:2b:6c`: host present, filtered at layer 3 |

## 4. Admin access: WireGuard VPN

Management is never published on WAN ([ADR-0008](../decisions/0008-admin-vpn.md)). Administrators connect to a WireGuard
instance on fw01 and reach VLAN 10 directly. Interim fallback: SSH local forward through ops01
(`ssh -N -L 8443:10.10.10.1:443 <admin>@192.168.123.20`, then `https://127.0.0.1:8443`).

| Item | Value |
|---|---|
| Instance | `wg-admin`, `wg0`, listen UDP 51820 on WAN, tunnel `10.10.99.1/24` |
| Interface | `wg0` assigned as `WG_ADMIN`, enabled, IPv4/IPv6 configuration **none** (the address belongs to the instance) |
| Peers | one per admin device, `/32` from `10.10.99.10` upward; peer name = person + device; no endpoint (roaming) |
| Client | split tunnel: `AllowedIPs = 10.10.99.0/24, 10.10.10.0/24`, `Endpoint = 192.168.123.3:51820` |
| Keys | generated on each side; only public keys are exchanged |

### 4.1 Rules

| Interface | Action | Proto | Source | Destination | Port | Notes |
|---|---|---|---|---|---|---|
| WAN | pass, log | UDP | any | WAN address | 51820 | **reply-to disabled** (section 4.2) |
| WG_ADMIN | pass | TCP | `10.10.99.0/24` | `10.10.10.0/24` | alias `MGMT_ADMIN_PORTS` (22, 443) | |
| WG_ADMIN | pass | ICMP | `10.10.99.0/24` | `10.10.10.0/24` | | |

Everything else from the tunnel hits the default deny, including the tunnel address `10.10.99.1` itself.
WAN option **Block private networks** is disabled because the underlay is RFC 1918 (R-10); **Block bogon networks** stays on.

### 4.2 reply-to on WAN

pf rules on an interface with a gateway get `reply-to <gateway>`: replies leave towards the gateway's MAC address so that
multi-WAN traffic returns through the WAN it arrived on. A client on the WAN subnet itself (here the admin workstation, `.1`)
then never receives the handshake response: fw01 counts it as sent (`wg show`: bytes sent, client: `0 B received`), but it is
delivered to the NAT gateway `.2`. Fix: **reply-to disabled on this rule only**, then **reset the state table**. The existing
UDP state keeps the old reply-to, and WireGuard reuses the same 5-tuple, so the rule change alone has no effect.

### 4.3 Verification

| Test | Expected |
|---|---|
| fw01 `wg show` | peer with the client's public key, `latest handshake` seconds old, bytes in both directions |
| client | `received` > 0 |
| `ping 10.10.10.1` | replies |
| `Test-NetConnection 10.10.10.1 -Port 443` | `TcpTestSucceeded : True` |
| `https://10.10.10.1` | OPNsense login |

Hosts in VLAN 10 other than fw01 are not reachable over the VPN until the cutover: their default gateway is not fw01 yet,
so replies to `10.10.99.0/24` take an asymmetric path.

## 5. Post-install: guest agent and installer removal

Order matters: the agent must run in the guest **before** Terraform enables it, because the provider then waits for
agent-reported addresses (`agent.timeout`, 15 min).

1. In fw01, install and start the agent; verify the package is really present (a GUI plugin install can be refused while
   a firmware update is pending, without an obvious error):

   ```sh
   sudo pkg install os-qemu-guest-agent        # plugin + qemu-guest-agent
   sysrc -a | grep -i qemu                     # qemu_guest_agent_enable: YES
   pkg info | grep -i qemu
   ```

2. Terraform: `agent.enabled = true`, `cdrom.file_id = "none"` (drive kept, medium ejected). The virtio serial channel
   is a new device, so the VM is power-cycled; a guest reboot does not apply it (`qm pending 101` shows it as pending).
3. Start the agent once the channel `/dev/vtcon/org.qemu.guest_agent.0` exists: `sudo service qemu-guest-agent start`.

**Verify:** `qm agent 101 ping` (no output), `qm guest cmd 101 network-get-interfaces` lists `vtnet0`, `vtnet1_vlan10`,
`wg0` with their addresses; `qm config 101` shows `agent: 1` and `ide2: none,media=cdrom`; `terraform plan` → `No changes.`

Snapshots taken for a change (`qm snapshot 101 pre-hardening`) are deleted once the change is verified.

## 6. Hardening

Snapshot before the change (`sudo qm snapshot 101 pre-hardening`), firmware updated to the latest 26.7.x first.

| Area | Setting |
|---|---|
| Named admin | user `sansiyigit`, group `admins`, shell `/bin/sh`, admin workstation public key; verified in a separate session before any root restriction |
| `root` | break-glass only; password in the password manager; console menu password-protected |
| SSH | enabled on LAN only; login group `admins`; root login and password login disabled; key authentication |
| sudo | `Ask password`: privileged shell commands run as the named user and are logged |
| Web GUI | listens on LAN only (`10.10.10.1`); session timeout 30 min; reached through the admin VPN |
| Console | keyboard layout Turkish (matches `keyboard_layout = "tr"`) |

**Verify** (VPN active): `ssh <admin>@10.10.10.1` logs in with the key; `sudo -l` prompts for the user password;
`ssh root@10.10.10.1` → `Permission denied`.
