# Runbook 09: Managing fw01 with Ansible

> Managed: VLAN interfaces, aliases, zone rules, DHCP. Policy tested from SERVERS and USERS; DMZ is tested with its first host.

OPNsense is configured from ops01 through its HTTPS API ([ADR-0009](../decisions/0009-firewall-as-code.md)).

## 1. API access (bootstrap, GUI)

| Item | Setting |
|---|---|
| Host name | `fw01.salvo.internal` |
| CA | `Salvo fw01 interim CA`, internal, RSA-2048, 825 days; private key never exported |
| GUI certificate | type Server, 397 days, CN `fw01.salvo.internal`, SAN `DNS:fw01.salvo.internal`, `IP:10.10.10.1` |
| Group `automation` | only the privileges the playbooks use; source networks `10.10.10.20/32` (ops01) |
| User `svc-ansible` | member of `automation`, scrambled password, no SSH key, one API key |

| Privilege | Needed for |
|---|---|
| `Firewall: Alias: Edit`, `Firewall: Aliases` | aliases |
| `Interfaces: VLAN` | VLAN devices |
| `Interfaces: Assign network ports` | interface assignment and addressing; covers every interface including WAN |
| `Firewall: Rules [new]` | filter rules |
| `Services: DHCP: Kea(v4)` | DHCP server |

On ops01:

```bash
chmod 600 ~/.secrets/fw01-api.txt                 # key=... / secret=..., as downloaded (R-03)
sed -i 's/\r$//' ~/.secrets/fw01-api.txt
sudo install -m 644 ~/fw01-ca.crt /usr/local/share/ca-certificates/salvo-fw01-ca.crt
sudo update-ca-certificates
echo '10.10.10.1  fw01.salvo.internal  fw01' | sudo tee -a /etc/hosts /etc/cloud/templates/hosts.debian.tmpl   # R-06
```

**Verify** (the credentials appear neither in the process list nor in the shell history):

```bash
( . ~/.secrets/fw01-api.txt; printf 'user = "%s:%s"\n' "$key" "$secret" \
  | curl -sS -K - -w '\n%{http_code}\n' https://fw01.salvo.internal/api/firewall/alias/searchItem )
```

`200` with the alias list. `401`: credentials. `403`: privilege missing. `curl: (60)`: trust or name mismatch.

## 2. Project

```
ansible/
├── ansible.cfg                                   inventory and local collections path
├── requirements.yml                              collection pinned to a commit
├── inventories/lab/hosts.yml
├── inventories/lab/group_vars/firewalls/main.yml connection settings and desired state (data)
└── playbooks/fw01.yml                            tasks (logic)
```

```bash
pipx inject ansible httpx requests
cd ~/salvo-infra/ansible
ansible-galaxy collection install -r requirements.yml
```

- `oxlorg.opnsense` supports one OPNsense version per release. The latest release, 26.1.11, predates OPNsense 26.7, so the
  collection is pinned to commit `db384316e4225c68e294688fae01fa69f7452d5d` (R-11).
- Both HTTP libraries are required at that commit, although the documentation asks for either one: a return annotation in
  `plugins/module_utils/base/api.py` names `requests.Session` and is evaluated at import.
- `reload` defaults to `false` in the module code: without `reload: true` a change is saved but not applied.
- `ansible_connection: local`: modules run on ops01 in Ansible's own interpreter (`ansible_playbook_python`).

## 3. Change procedure

```bash
ansible-playbook playbooks/fw01.yml --check --diff     # review
ansible-playbook playbooks/fw01.yml --diff             # apply
ansible-playbook playbooks/fw01.yml --check            # changed=0
```

Existing configuration is adopted by describing it in code until a check run reports `changed=0`.

## 4. VLAN interfaces

| VLAN | Interface | Device | Address |
|---|---|---|---|
| 10 | LAN (MGMT) | `vtnet1_vlan10` | `10.10.10.1/24`, created at the console, not managed by Ansible (it carries the API session) |
| 20 | SERVERS | `vlan0.20` | `10.10.20.1/24` |
| 30 | USERS | `vlan0.30` | `10.10.30.1/24` |
| 100 | DMZ | `vlan0.100` | `10.10.100.1/24` |

- Devices: `oxlorg.opnsense.interface_vlan` on parent `vtnet1`.
- Assignment and address: the collection's `interface_assignment` module has no address fields at the pinned commit, so the playbook
  calls `interfaces/assignment/search_item`, `add_item` and `reconfigure` through `oxlorg.opnsense.raw`. It adds missing
  interfaces, corrects wrong addresses, applies only when a change is pending, and asserts the resulting addresses.
- **OPNsense 26.7.6 or newer is required.** Earlier 26.7 releases have the same endpoints but no address fields: they accept the
  request and silently create the interface without an address. The playbook checks for the field before it writes.
- Interfaces are locked against removal and start without rules, so inbound traffic is denied by default.

**Verify:** a second playbook run reports `changed=0 failed=0`; `ifconfig` on fw01 shows the three devices with their addresses.

## 5. Zone policy

Data in `group_vars/firewalls/main.yml` (`firewall_rules`), expanded to one rule per zone. Rules with several interfaces are avoided:
OPNsense evaluates them as floating rules, ahead of all interface rules.

| Seq | Rule | SERVERS | USERS | DMZ |
|---|---|---|---|---|
| 100 | DNS to firewall | pass | pass | pass |
| 110 | NTP to firewall | pass | pass | pass |
| 120 | ping firewall | pass | pass | pass |
| 500 | private networks (`RFC1918`) | block, log | block, log | block, log |
| 900 | internet | 80, 443 | any | 80, 443 |
| - | everything else | default deny | default deny | default deny |

Rule 500 precedes 900, so the internet rules match public destinations only. It also covers the underlay (Proxmox) and every address of
the firewall, including its GUI. Sources are limited to the zone's own network.

Consequence: hosts in SERVERS and DMZ must use fw01 for DNS and NTP; public resolvers and time servers are not reachable.

Administrators reach the zones over the VPN: rule `WGADMIN: SSH to zones`, source `10.10.99.0/24`, destination alias `SALVO_ZONES`, TCP 22.
The source is stated explicitly because the tunnel interface has no address of its own, so its "net" macro is empty.

### 5.1 Test from SERVERS (test02, `10.10.20.30`), 2026-12-02

| Test | Expected and observed |
|---|---|
| `getent hosts archive.ubuntu.com` | resolves through fw01 |
| `curl -sI http://archive.ubuntu.com` | HTTP response |
| `ping 10.10.20.1` | replies |
| `nc -zvw3 10.10.10.20 22` (ops01) | blocked |
| `nc -zvw3 192.168.123.10 8006` (Proxmox API) | blocked |
| `nc -zvw3 10.10.10.1 443` (fw01 GUI) | blocked |
| `nc -zvw3 1.1.1.1 53` (public resolver) | blocked |

All blocked targets were reachable from the management side at the time. DMZ is tested when its first host is built.

### 5.2 Test from USERS (test02, DHCP lease), 2026-12-02

| Test | Expected and observed |
|---|---|
| `getent hosts archive.ubuntu.com` | resolves through fw01 |
| `nc -zvw3 1.1.1.1 53` | open (blocked from SERVERS) |
| ops01:22, Proxmox API:8006, fw01 GUI:443 | blocked |

## 6. DHCP for USERS (interim, until AD in stage 3)

Kea on fw01: pool `10.10.30.100-10.10.30.199`, lease 8 h, gateway, DNS and NTP `10.10.30.1`, domain `salvo.internal`. Servers keep static
addresses. The playbook manages `dhcp_subnet` and `dhcp_general` from `firewall_dhcp`; Kea adds its own filter rules for DHCP traffic.

**Verify:** `tcpdump -vni vlan0.30 port 67 or port 68` on fw01 shows Discover, Offer, Request and Ack; the lease is listed under
Services, Kea DHCP, Leases. Port 67 must not be held by dnsmasq (`sockstat -4l -p 67`) before Kea is enabled.
