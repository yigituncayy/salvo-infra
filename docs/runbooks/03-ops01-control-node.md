# Runbook 03: ops01, IaC control node (VM 100)

ops01 is the only manually built guest. It runs Terraform, Ansible and Git. Until the stage 2 cutover it was also the SSH bastion
([ADR-0004](../decisions/0004-ops01-bastion-and-control-node.md)). Everything provisioned after it is defined in code.

## 1. Provisioning (on pve)

```bash
sudo qm clone 9000 100 --name ops01 --full
sudo qm set 100 --memory 2048 --cores 2 --onboot 1
sudo qm set 100 --net0 virtio,bridge=vmbr0
sudo qm set 100 --net1 virtio,bridge=vmbr1,tag=10
sudo qm set 100 --ipconfig0 ip=192.168.123.20/24,gw=192.168.123.2
sudo qm set 100 --ipconfig1 ip=10.10.10.20/24
sudo qm set 100 --nameserver 192.168.123.2 --searchdomain salvo.internal
sudo qm set 100 --ciuser sansiyigit --sshkeys <admin public key file>
sudo qm disk resize 100 scsi0 32G
sudo qm start 100
```

`net0` provides API reachability before the firewall exists; `net1` is an access port in VLAN 10. Dual-homing (R-02) ended with the cutover in section 6.

After first boot: `cloud-init status --wait`, `sudo apt full-upgrade -y`, `timedatectl` (NTP synchronised).

## 2. Toolchain

| Tool | Source | Version at build |
|---|---|---|
| Git | Ubuntu archive | 2.43 |
| Terraform | HashiCorp apt repository, `signed-by` keyring | 1.17 |
| Ansible + ansible-lint | pipx (isolated venv, pinned independently of the OS) | core 2.21 |

```bash
wget -O - https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
  | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install -y git terraform pipx
pipx install --include-deps ansible
pipx inject --include-apps ansible ansible-lint
pipx ensurepath
```

Commits use the GitHub noreply address (`git config --global user.email <id>+<user>@users.noreply.github.com`).

## 3. Interim name resolution (R-06)

No internal DNS exists before stage 3. cloud-init renders `/etc/hosts` at every boot (`manage_etc_hosts: true`), so the static
entry is placed in the source template `/etc/cloud/templates/hosts.debian.tmpl` and mirrored into `/etc/hosts`:

```
192.168.123.10  pve.salvo.internal  pve
```

**Verify:** `getent hosts pve.salvo.internal`.

## 4. Terraform credentials (interim, R-03)

```bash
install -d -m 700 ~/.secrets
install -m 600 /dev/null ~/.secrets/proxmox.env
```

`~/.secrets/proxmox.env` (secret entered with an editor, never on the command line):

```bash
export PROXMOX_VE_ENDPOINT="https://pve.salvo.internal:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!ops01=<secret>"
```

The file exists with mode 0600 before any secret is written. `PROXMOX_VE_INSECURE` is not set; TLS is verified
([runbook 05](05-tls-trust.md)). Loaded per session with `source`; replaced by OpenBao in stage 4.

**Verify:**

```bash
source ~/.secrets/proxmox.env
curl -sS -H "Authorization: PVEAPIToken=${PROXMOX_VE_API_TOKEN}" https://pve.salvo.internal:8006/api2/json/version
```

## 5. Bastion access (until the stage 2 cutover)

Admin workstation `~/.ssh/config`:

```
Host ops01
    HostName 192.168.123.20
    User sansiyigit

Host 10.10.*.*
    User sansiyigit
    ProxyJump ops01
```

Private keys stay on the workstation; ops01 only forwards the session. No route into the VLANs is added on the workstation side.

Replaced by the admin VPN ([runbook 08](08-fw01-provisioning.md), section 4). ops01 is reached at `10.10.10.20`.

## 6. Cutover behind fw01 (2026-12-02)

Volatile trial first, with a scheduled reboot as automatic rollback:

```bash
sudo shutdown -r +20
sudo ip route replace default via 10.10.10.1 dev eth1
sudo resolvectl dns eth1 10.10.10.1
sudo resolvectl domain eth1 '~.' salvo.internal
# from a new session to 10.10.10.20:
sudo ip link set eth0 down
```

Checked in that state: `git fetch`, `terraform plan` (`No changes.`), `ansible-playbook playbooks/fw01.yml --check` (`changed=0 failed=0`).
Then `sudo shutdown -c` and, on pve:

```bash
sudo qm shutdown 100
sudo qm snapshot 100 pre-cutover
sudo qm set 100 --delete net0,ipconfig0
sudo qm set 100 --ipconfig1 ip=10.10.10.20/24,gw=10.10.10.1 --nameserver 10.10.10.1
sudo qm start 100
```

Changed cloud-init data counts as a new instance: the network configuration is rewritten and the SSH host keys are regenerated.

**Break-glass (R-12).** With fw01 down, ops01 has no path to the Proxmox API. From pve: roll back or repair fw01 on its console, or
restore the direct path temporarily:

```bash
sudo qm set 100 --net0 virtio,bridge=vmbr0 --ipconfig0 ip=192.168.123.20/24
```
