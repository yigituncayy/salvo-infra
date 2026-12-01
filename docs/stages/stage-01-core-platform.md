# Stage 1: Core platform and automation base

**Status:** done, 2026-11-26 · **Result:** a hardened Proxmox VE host, a golden Ubuntu image, a control node, least-privilege
API automation over verified TLS, and the first VM provisioned and lifecycle-tested entirely through Terraform.

## 1. Scope and outcome

| Area | Delivered |
|---|---|
| Hypervisor | Proxmox VE 9.2 on Debian 13, no-subscription repositories, FQDN `pve.salvo.internal` consistent in hosts, resolver and certificate |
| Network | `vmbr0` (management, 192.168.123.0/24); `vmbr1` VLAN-aware bridge without uplink, Salvo's internal switch |
| Image | VM 9000 `ubuntu-2404-template`: Ubuntu 24.04 cloud image, checksum-verified, guest agent baked in, serial console |
| Control node | VM 100 `ops01`: Terraform, Ansible, Git; SSH bastion into the VLANs |
| Access control | named admin group, `root@pam` break-glass, service account `terraform@pve` with a privilege-separated, expiring token scoped by custom roles |
| Transport security | Proxmox CA trusted on ops01 after out-of-band fingerprint check; certificate name and SANs corrected; no insecure mode |
| SSH | named sudo admin on pve, key-only authentication, root key-only (break-glass) |
| IaC | Terraform root module `terraform/envs/lab`, pinned provider, reviewed saved plans, reference VM test01 |
| Repository | `salvo-infra`, public; guardrails before the first commit |

## 2. Build sequence

| # | Step | Procedure |
|---|---|---|
| 1 | Repositories, full upgrade, node identity, `vmbr1` | [runbook 01](../runbooks/01-proxmox-host.md) |
| 2 | Cloud image verification, offline customisation, template 9000 | [runbook 02](../runbooks/02-cloud-init-template.md) |
| 3 | ops01: clone, dual NIC, toolchain, interim name resolution, credentials file, bastion | [runbook 03](../runbooks/03-ops01-control-node.md) |
| 4 | Admin group, pool, TF-* roles, service account, token, ACLs | [runbook 04](../runbooks/04-proxmox-rbac.md) |
| 5 | Certificate reissue, CA trust on ops01, TLS verification matrix | [runbook 05](../runbooks/05-tls-trust.md) |
| 6 | Named admin, sshd policy drop-in, verification | [runbook 06](../runbooks/06-ssh-hardening.md) |
| 7 | Repository and guardrails, provider, test01, lifecycle tests | [runbook 07](../runbooks/07-terraform-first-vm.md) |
| 8 | Publication: deploy key scoped to the repository, first push | section 6 |

## 3. Topology at the end of stage 1

```mermaid
flowchart TB
  ws["Admin workstation"]
  subgraph underlay["192.168.123.0/24"]
    gw["NAT gateway / DNS .2"]
    pve["pve .10<br/>Proxmox VE 9.2"]
    ops01["ops01 .20<br/>VM 100"]
  end
  subgraph vmbr1["vmbr1, VLAN-aware, no uplink"]
    v10["VLAN 10 MGMT 10.10.10.0/24<br/>ops01 .20 · test01 .30"]
  end
  ws -- "SSH, keys" --> ops01
  ws -- "SSH, HTTPS 8006" --> pve
  ops01 -- "API, verified TLS, scoped token" --> pve
  ops01 --- v10
  ws -. "ProxyJump ops01" .-> v10
```

## 4. Code as committed

Repository layout after stage 1:

```
salvo-infra/
├── .gitignore
├── README.md
├── docs/
└── terraform/envs/lab/
    ├── .terraform.lock.hcl
    ├── versions.tf
    ├── providers.tf
    ├── main.tf
    ├── variables.tf
    ├── outputs.tf
    ├── vm_test01.tf
    └── keys.local.auto.tfvars.example
```

### `.gitignore`

Created and tested (`git check-ignore -v`) before the first commit.

```gitignore
# --- Terraform ---
**/.terraform/*
*.tfstate
*.tfstate.*
.terraform.tfstate.lock.info
*.tfplan
crash.log
crash.*.log
override.tf
override.tf.json
*_override.tf
*_override.tf.json
# secret variable files (normal terraform.tfvars has no secrets and IS committed)
*.secret.tfvars
secrets.auto.tfvars

# --- Secrets and keys ---
.secrets/
*.env
*.pem
*.key
*.kdbx
id_*
!*.pub

# --- Ansible ---
*.retry
.vault_pass*

# --- Editors / OS ---
.vscode/
*.swp

# --- Local, machine-specific values (SSH public keys etc.). Never public. ---
*.local.auto.tfvars
```

### `versions.tf`

```hcl
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.89.0"
    }
  }
}
```

`~> 0.89.0` accepts patch releases only; provider builds and hashes are fixed in the committed `.terraform.lock.hcl`.

### `providers.tf`

```hcl
# Connection settings come from environment variables, never from code:
#   PROXMOX_VE_ENDPOINT  = https://pve.salvo.internal:8006/
#   PROXMOX_VE_API_TOKEN = terraform@pve!ops01=<secret>   (~/.secrets/proxmox.env)
# TLS is verified against the system trust store (Proxmox CA, runbook 05).
# insecure = true is deliberately NOT set.
provider "proxmox" {}
```

### `main.tf`

```hcl
# Read-only checks: prove Terraform can reach Proxmox with the token.

data "proxmox_version" "pve" {}

data "proxmox_virtual_environment_vms" "visible" {
  node_name = "pve"
}
```

`proxmox_version` replaces the deprecated `proxmox_virtual_environment_version`.
`visible` doubles as a least-privilege test: it must list only the template and pool members, never ops01.

### `variables.tf`

```hcl
variable "admin_user" {
  description = "Admin account that cloud-init creates on new VMs"
  type        = string
  default     = "sansiyigit"
}

variable "ssh_public_keys" {
  description = "Public SSH keys allowed to log in as the admin user (public keys only, never private)"
  type        = list(string)
}
```

### `keys.local.auto.tfvars.example`

```hcl
# Copy to keys.local.auto.tfvars (gitignored) and put your public key(s) in it.
ssh_public_keys = [
  "ssh-ed25519 AAAA...REPLACE... user@host",
]
```

`ssh_public_keys` has no default, so a fresh clone fails at plan time until the local file exists: no workstation-specific
value is ever committed ([ADR-0005](../decisions/0005-public-repository-guardrails.md)).

### `outputs.tf`

```hcl
output "proxmox_version" {
  description = "Proxmox VE version reported by the API"
  value       = data.proxmox_version.pve.version
}

output "visible_vms" {
  description = "VMs the terraform token is allowed to see (least privilege check)"
  value       = [for vm in data.proxmox_virtual_environment_vms.visible.vms : "${vm.vm_id} ${vm.name}"]
}

output "test01_ipv4" {
  description = "IPv4 addresses reported by the guest agent, one list per interface"
  value       = proxmox_virtual_environment_vm.test01.ipv4_addresses
}
```

### `vm_test01.tf`

```hcl
# test01: reference VM built by Terraform. Throwaway test machine on VLAN 10.
resource "proxmox_virtual_environment_vm" "test01" {
  name        = "test01"
  description = "Managed by Terraform (salvo-infra/terraform/envs/lab). Do not edit by hand."
  tags        = ["terraform", "lab", "test", "vlan10"]
  node_name   = "pve"
  vm_id       = 200
  pool_id     = "salvo"

  clone {
    vm_id = 9000
    full  = true
  }

  agent {
    enabled = true
  }

  operating_system {
    type = "l26"
  }

  cpu {
    cores = 1
    type  = "host"
  }

  memory {
    dedicated = 1024
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 10
    discard      = "on"
    ssd          = true
  }

  network_device {
    bridge  = "vmbr1"
    vlan_id = 10
  }

  serial_device {}

  vga {
    type = "serial0"
  }

  initialization {
    datastore_id = "local-lvm"

    ip_config {
      ipv4 {
        address = "10.10.10.30/24"
      }
    }

    dns {
      domain  = "salvo.internal"
      servers = ["192.168.123.2"]
    }

    user_account {
      username = var.admin_user
      keys     = var.ssh_public_keys
    }
  }
}
```

The hardware block mirrors template 9000 exactly (CPU type, disk options, controller, serial console), so a clone produces
no drift ([ADR-0006](../decisions/0006-vm-baseline.md)). No gateway on VLAN 10 until stage 2.

## 5. Operating procedure

```bash
source ~/.secrets/proxmox.env                 # once per session; never in ~/.bashrc
cd ~/salvo-infra/terraform/envs/lab
terraform fmt -check && terraform validate
terraform plan -out=change.tfplan
terraform show change.tfplan | grep -E '^\s+[~-]'
terraform apply change.tfplan
```

Lifecycle exercises performed on test01 and their observed plan semantics are recorded in [runbook 07](../runbooks/07-terraform-first-vm.md):
in-place change, out-of-band drift and reversion, forced replacement (`vm_id`), destroy and rebuild.

## 6. Publication

| Control | Implementation |
|---|---|
| Authentication to GitHub | ED25519 **deploy key** generated on ops01 with a passphrase, write access to `salvo-infra` only; an ops01 compromise cannot reach other repositories |
| Client config | `~/.ssh/config` entry for `github.com` with `IdentityFile` and `IdentitiesOnly yes` |
| Host authenticity | GitHub's host key fingerprint compared with the published value before first connect |
| Commit identity | GitHub noreply address |
| Content | no secrets, no state, no plans, no workstation values; enforced by `.gitignore` and verified before the first push |
| Platform guardrails | secret scanning and push protection enabled on the repository |

```bash
ssh -T git@github.com                      # "Hi <owner>/salvo-infra! ..." confirms a repository-scoped key
git remote add origin git@github.com:<owner>/salvo-infra.git
git push -u origin main
```

## 7. Verification evidence

| Check | Result |
|---|---|
| Certificate | `CN=pve.salvo.internal`; SAN `DNS:pve.salvo.internal`, `DNS:pve`, `IP:192.168.123.10`; issuer `PVE Cluster Manager CA` |
| TLS matrix from ops01 | IP SAN `401`, DNS SAN `401`, name outside SAN `curl: (60)` |
| Token scope | `visible_vms` lists only template 9000 and pool members; ops01 is invisible |
| sshd policy | `sshd -T`: `permitrootlogin without-password`, `passwordauthentication no`, `kbdinteractiveauthentication no`; password attempt → `Permission denied (publickey)` |
| Terraform | plan/apply/destroy/rebuild of test01 reproducible; no drift after clone |
| Repository | ignored paths confirmed with `git check-ignore -v`; first push successful |

## 8. Decisions and risks

Decisions: [ADR-0001](../decisions/0001-internal-domain.md) internal domain ·
[ADR-0002](../decisions/0002-privilege-separated-api-token.md) privilege-separated token ·
[ADR-0003](../decisions/0003-verified-tls.md) verified TLS ·
[ADR-0004](../decisions/0004-ops01-bastion-and-control-node.md) bastion and control node ·
[ADR-0005](../decisions/0005-public-repository-guardrails.md) public repository guardrails ·
[ADR-0006](../decisions/0006-vm-baseline.md) VM baseline.

Risks carried into stage 2 ([register](../risk-register.md)): R-01 MFA, R-02 dual-homed ops01, R-03 token file, R-05 Proxmox CA,
R-06 static hosts entry, R-07 key passphrase. R-04 (root and password SSH) closed in this stage.

Non-obvious platform behaviour found: [lessons learned](../lessons-learned.md) 1-3.

## 9. Handover to stage 2

- VLAN 10 has no gateway: test01's first-boot upgrade cannot complete until fw01 routes and NATs it.
- ops01 reaches the API through `vmbr0` (R-02); the cutover through the firewall removes that path.
- Token expiry: rotate before 2027-02-21 ([runbook 04](../runbooks/04-proxmox-rbac.md)).
