# Stage 2: Edge firewall

**Status:** built and tested, 2026-12-02. Open before closing: MFA (R-01) and the admin key passphrase (R-07).
**Result:** fw01 (OPNsense) is the only path between the Salvo networks, the management plane and the internet. Its policy is defined in
Git, applied through the API and verified from inside the zones.

## 1. Scope and outcome

| Area | Delivered |
|---|---|
| Firewall | VM 101 `fw01`, defined in Terraform, installed from a signature-verified ISO, guest agent active |
| Segmentation | VLAN 10 MGMT, 20 SERVERS, 30 USERS, 100 DMZ on one 802.1Q trunk; fw01 is the gateway of each |
| Policy | zones reach fw01 for DNS, NTP and ping, and the internet; private networks are blocked and logged; default deny |
| NAT | OPNsense automatic outbound NAT to the WAN address |
| DHCP | Kea for USERS, interim until Active Directory (stage 3) |
| Administration | WireGuard VPN with per-device keys; no management service on WAN |
| Automation | Ansible from ops01 as API user `svc-ansible`, limited by privilege and by source address |
| Control node | ops01 moved behind fw01; its interface on the underlay is removed |

## 2. Build sequence

| # | Step | Procedure |
|---|---|---|
| 1 | ISO chain of trust, VM definition, installation, addressing | [runbook 08](../runbooks/08-fw01-provisioning.md), sections 1-3 |
| 2 | Admin VPN, guest agent, hardening | runbook 08, sections 4-6 |
| 3 | API access, verified TLS, Ansible project | [runbook 09](../runbooks/09-ansible-fw01.md), sections 1-3 |
| 4 | VLAN interfaces | runbook 09, section 4 |
| 5 | Pilot: test01 routed through fw01 | section 5 below |
| 6 | Zone policy and tests | runbook 09, section 5 |
| 7 | ops01 cutover | [runbook 03](../runbooks/03-ops01-control-node.md), section 6 |
| 8 | DHCP for USERS | runbook 09, section 6 |

## 3. Topology and policy at the end of stage 2

Diagram: [network plan](../network-plan.md). Assignments: [prefixes](../ipam/prefixes.csv), [addresses](../ipam/ip-addresses.csv).

| From | fw01 | Other private networks | Internet |
|---|---|---|---|
| SERVERS | DNS, NTP, ping | blocked, logged | TCP 80, 443 |
| USERS | DNS, NTP, ping | blocked, logged | any |
| DMZ | DNS, NTP, ping | blocked, logged | TCP 80, 443 |
| MGMT | any (OPNsense default LAN rule) | any | any |
| Admin VPN | SSH, HTTPS, ping | MGMT: SSH, HTTPS, ping; zones: SSH | not routed (split tunnel) |

## 4. Code as committed

### `terraform/envs/lab/vm_fw01.tf`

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
    enabled = true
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
    file_id   = "none"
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

A build from scratch needs the ISO attached, the agent disabled and the tags applied in a second step: runbook 08, sections 2.1 and 5.

### `terraform/envs/lab/vm_test01.tf` (changed block)

```hcl
    ip_config {
      ipv4 {
        address = "10.10.10.30/24"
        gateway = "10.10.10.1"
      }
    }

    dns {
      domain  = "salvo.internal"
      servers = ["10.10.10.1"]
    }
```

### `terraform/envs/lab/vm_test02.tf` (differences from test01)

| Argument | Value |
|---|---|
| `name`, `vm_id` | `test02`, `201` |
| `tags` | `["terraform", "lab", "test", "vlan30"]` |
| `network_device.vlan_id` | `30` |
| `ip_config.ipv4` | `address = "dhcp"`, no gateway |
| `dns.servers` | `["10.10.30.1"]` |

The DNS server is set explicitly: without it, Proxmox passes the host's own resolver to the guest, which the policy blocks.

### `ansible/ansible.cfg`

```ini
[defaults]
inventory = inventories/lab/hosts.yml
collections_path = ./.collections
```

### `ansible/requirements.yml`

```yaml
---
collections:
  # Pinned commit: release 26.1.11 predates OPNsense 26.7, main supports it.
  # Replace with the 26.7 release tag once published.
  - name: https://github.com/O-X-L/ansible-opnsense.git
    type: git
    version: db384316e4225c68e294688fae01fa69f7452d5d
```

### `ansible/inventories/lab/hosts.yml`

```yaml
---
all:
  children:
    firewalls:
      hosts:
        fw01:
          opnsense_host: fw01.salvo.internal
```

### `ansible/inventories/lab/group_vars/firewalls/main.yml`

```yaml
---
# Modules run on the control node and talk to the OPNsense API over HTTPS.
ansible_connection: local
ansible_python_interpreter: "{{ ansible_playbook_python }}"

opnsense_credential_file: "{{ lookup('env', 'HOME') }}/.secrets/fw01-api.txt"

firewall_aliases:
  - name: MGMT_ADMIN_PORTS
    type: port
    content: ["22", "443"]
    description: SSH and HTTPS for admins
  - name: WEB_PORTS
    type: port
    content: ["80", "443"]
    description: HTTP and HTTPS
  - name: RFC1918
    type: network
    content: ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
    description: All private networks
  - name: SALVO_ZONES
    type: network
    content: ["10.10.20.0/24", "10.10.30.0/24", "10.10.100.0/24"]
    description: SERVERS, USERS and DMZ networks

# VLAN 10 was created at the console during installation and is not managed here.
firewall_vlans:
  - { tag: 20, description: SERVERS, address: 10.10.20.1/24 }
  - { tag: 30, description: USERS, address: 10.10.30.1/24 }
  - { tag: 100, description: DMZ, address: 10.10.100.1/24 }

# Evaluated per interface in sequence order, first match wins.
# "(self)" is the firewall itself. Everything not listed is denied.
firewall_rules:
  - name: DNS to firewall
    zones: [SERVERS, USERS, DMZ]
    sequence: 100
    action: pass
    protocol: TCP/UDP
    destination: "(self)"
    port: "53"
  - name: NTP to firewall
    zones: [SERVERS, USERS, DMZ]
    sequence: 110
    action: pass
    protocol: UDP
    destination: "(self)"
    port: "123"
  - name: Ping firewall
    zones: [SERVERS, USERS, DMZ]
    sequence: 120
    action: pass
    protocol: ICMP
    destination: "(self)"
  - name: Block private networks
    zones: [SERVERS, USERS, DMZ]
    sequence: 500
    action: block
    destination: RFC1918
    log: true
  - name: Web to internet
    zones: [SERVERS, DMZ]
    sequence: 900
    action: pass
    protocol: TCP
    port: WEB_PORTS
  - name: Internet
    zones: [USERS]
    sequence: 900
    action: pass
  - name: SSH to zones
    zones: [WGADMIN]
    sequence: 200
    action: pass
    protocol: TCP
    source: 10.10.99.0/24
    destination: SALVO_ZONES
    port: "22"

# Interim DHCP on fw01, replaced by the domain controller in stage 3.
firewall_dhcp:
  - zone: USERS
    subnet: 10.10.30.0/24
    pool: 10.10.30.100-10.10.30.199
    gateway: 10.10.30.1
```

### `ansible/playbooks/fw01.yml`

```yaml
---
- name: Configure fw01
  hosts: firewalls
  gather_facts: false
  module_defaults:
    group/oxlorg.opnsense.all:
      firewall: "{{ opnsense_host }}"
      api_credential_file: "{{ opnsense_credential_file }}"
      ssl_verify: true

  tasks:
    - name: Ensure VLAN devices exist on the LAN trunk
      oxlorg.opnsense.interface_vlan:
        interface: vtnet1
        vlan: "{{ item.tag }}"
        device: "vlan0.{{ item.tag }}"
        description: "{{ item.description }}"
        state: present
        reload: true
      loop: "{{ firewall_vlans }}"
      loop_control:
        label: "{{ item.tag }} {{ item.description }}"

    - name: Read assigned interfaces
      oxlorg.opnsense.raw:
        url: interfaces/assignment/search_item
      register: fw_interfaces

    - name: Require an OPNsense version with interface addresses in the API
      ansible.builtin.assert:
        that: fw_interfaces.response.rows | selectattr('ipaddr', 'defined') | list | length > 0
        fail_msg: OPNsense 26.7.6 or newer is required. Older versions ignore the address silently.

    # The collection has no module for interface addresses yet.
    - name: Assign missing VLAN interfaces with their gateway address
      oxlorg.opnsense.raw:
        url: interfaces/assignment/add_item
        action: post
        data:
          interface:
            if: "vlan0.{{ item.tag }}"
            descr: "{{ item.description }}"
            enable: "1"
            lock: "1"
            type4: staticv4
            ipaddr: "{{ item.address }}"
      loop: "{{ firewall_vlans }}"
      loop_control:
        label: "{{ item.description }} {{ item.address }}"
      when: ('vlan0.' ~ item.tag) not in (fw_interfaces.response.rows | map(attribute='if') | list)
      register: fw_assigned

    - name: Correct VLAN interfaces with a wrong address
      oxlorg.opnsense.raw:
        url: "interfaces/assignment/set_item/{{ fw_current.identifier }}"
        action: post
        data:
          interface:
            enable: "1"
            type4: staticv4
            ipaddr: "{{ item.address }}"
      vars:
        fw_current: "{{ fw_interfaces.response.rows | selectattr('if', 'equalto', 'vlan0.' ~ item.tag) | first | default({}) }}"
      loop: "{{ firewall_vlans }}"
      loop_control:
        label: "{{ item.description }} {{ item.address }}"
      when:
        - fw_current | length > 0
        - fw_current.ipaddr != item.address
      register: fw_corrected

    - name: Apply pending interface changes
      oxlorg.opnsense.raw:
        url: interfaces/assignment/reconfigure
        action: post
        timeout: 60
      when: >-
        fw_assigned is changed or
        fw_corrected is changed or
        (fw_interfaces.response.rows | rejectattr('pending_action', 'equalto', '') | list | length > 0)

    - name: Ensure aliases are defined
      oxlorg.opnsense.alias:
        name: "{{ item.name }}"
        type: "{{ item.type }}"
        content: "{{ item.content }}"
        description: "{{ item.description }}"
        state: present
        reload: true
      loop: "{{ firewall_aliases }}"
      loop_control:
        label: "{{ item.name }}"

    - name: Read the resulting interfaces
      oxlorg.opnsense.raw:
        url: interfaces/assignment/search_item
      register: fw_interfaces_final

    - name: Verify the gateway addresses
      ansible.builtin.assert:
        that: >-
          fw_interfaces_final.response.rows
          | selectattr('if', 'equalto', 'vlan0.' ~ item.tag)
          | selectattr('ipaddr', 'equalto', item.address) | list | length == 1
        quiet: true
      loop: "{{ firewall_vlans }}"
      loop_control:
        label: "{{ item.description }} {{ item.address }}"
      when: not ansible_check_mode

    - name: Ensure zone rules are defined
      oxlorg.opnsense.rule:
        description: "{{ item.1 }}: {{ item.0.name }}"
        match_fields: [description]
        interface: ["{{ fw_zone_ids[item.1] }}"]
        sequence: "{{ item.0.sequence }}"
        action: "{{ item.0.action }}"
        protocol: "{{ item.0.protocol | default('any') }}"
        source_net: "{{ item.0.source | default(fw_zone_ids[item.1]) }}"
        destination_net: "{{ item.0.destination | default('any') }}"
        destination_port: "{{ item.0.port | default('') }}"
        log: "{{ item.0.log | default(false) }}"
        state: present
        reload: true
      vars:
        fw_zone_ids: "{{ fw_interfaces_final.response.rows | items2dict(key_name='descr', value_name='identifier') }}"
      loop: "{{ firewall_rules | subelements('zones') }}"
      loop_control:
        label: "{{ item.1 }}: {{ item.0.name }}"

    - name: Ensure DHCP subnets are defined
      oxlorg.opnsense.dhcp_subnet:
        subnet: "{{ item.subnet }}"
        description: "{{ item.zone }}"
        pools: ["{{ item.pool }}"]
        auto_options: false
        gateway: ["{{ item.gateway }}"]
        dns: ["{{ item.gateway }}"]
        ntp_servers: ["{{ item.gateway }}"]
        domain: salvo.internal
        state: present
        reload: true
      loop: "{{ firewall_dhcp }}"
      loop_control:
        label: "{{ item.zone }} {{ item.pool }}"

    - name: Ensure the DHCP server listens on the client zones
      oxlorg.opnsense.dhcp_general:
        enabled: true
        interfaces: "{{ firewall_dhcp | map(attribute='zone') | map('extract', fw_zone_ids) | list }}"
        lifetime: 28800
        reload: true
      vars:
        fw_zone_ids: "{{ fw_interfaces_final.response.rows | items2dict(key_name='descr', value_name='identifier') }}"
```

`.gitignore` additionally excludes `ansible/.collections/`.

## 5. Verification evidence

| Check | Result |
|---|---|
| ISO | two-source key comparison, signed checksum list and image signature valid |
| WAN | inbound ICMP unanswered; inbound pass rule for UDP 51820 only |
| VPN | handshake, `https://10.10.10.1` and SSH reachable; the `reply-to` fault found on the way is in runbook 08 |
| NAT | traffic from test01 (`10.10.10.30`) leaves WAN with source `192.168.123.3` |
| API | alias list over verified TLS: HTTP 200 |
| Ansible | repeated check run: `changed=0 failed=0` |
| Policy from SERVERS | name resolution, web and gateway ping work; ops01:22, Proxmox:8006, fw01 GUI:443 and 1.1.1.1:53 blocked |
| Policy from USERS | name resolution and 1.1.1.1:53 work; ops01:22, Proxmox:8006 and fw01 GUI:443 blocked |
| DHCP | lease from the pool; Discover, Offer, Request, Ack on `vlan0.30` |
| Cutover | from ops01 through fw01: `git fetch`, `terraform plan` (`No changes.`), Ansible check run |

**Not tested:** the DMZ rules (no host yet).

## 6. Not managed as code

| Item | Reason | Reference |
|---|---|---|
| WAN and VLAN 10 interfaces | carry the administrative and API sessions | runbook 08, section 3 |
| WireGuard instance, peers and their first rules | administrative access path | runbook 08, section 4 |
| Hardening settings, users, API key, certificates | bootstrap | runbook 08, section 6; runbook 09, section 1 |
| LAN default allow rule | OPNsense installation default; to be narrowed | |

## 7. Decisions and risks

Decisions: [ADR-0007](../decisions/0007-terraform-access-to-wan-bridge.md) WAN bridge access ·
[ADR-0008](../decisions/0008-admin-vpn.md) admin VPN · [ADR-0009](../decisions/0009-firewall-as-code.md) firewall as code.

Closed: R-02. New: R-08 to R-12. Carried: R-01, R-03, R-05, R-06, R-07 ([register](../risk-register.md)).
Platform behaviour found: [lessons learned](../lessons-learned.md) 4-6.

## 8. Handover to stage 3

- SERVERS accepts no connections from USERS yet: domain logon, DNS and DHCP relay need explicit rules.
- Hosts in SERVERS and DMZ must use fw01 for DNS and NTP; public servers are not reachable.
- DHCP for USERS moves from Kea to the domain controller.
- The static host entries on ops01 (R-06) are removed once AD DNS serves `salvo.internal`.
