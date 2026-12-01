# salvo-infra

Infrastructure as Code for **Salvo Logistics**, a fictional mid-size logistics company, built on Proxmox VE.
The repository grows stage by stage from a single hypervisor to a complete enterprise environment: segmented network,
firewall, Active Directory, PKI, mail, monitoring, Kubernetes, a VXLAN/EVPN data-centre fabric and CI/CD.

All provisioning after the initial bootstrap is done through code. Every manual step, design decision and accepted risk is
documented in [`docs/`](docs/README.md).

## Architecture (stage 1)

```mermaid
flowchart TB
  ws["Admin workstation"]
  subgraph underlay["Underlay 192.168.123.0/24"]
    pve["pve.salvo.internal<br/>Proxmox VE 9.2"]
    ops01["ops01<br/>IaC control node + bastion"]
  end
  subgraph vmbr1["vmbr1: VLAN-aware bridge"]
    mgmt["VLAN 10 MGMT 10.10.10.0/24"]
  end
  ws -- "SSH (keys only)" --> ops01
  ops01 -- "Proxmox API, verified TLS,<br/>least-privilege token" --> pve
  ops01 --- mgmt
  ws -. "ProxyJump via ops01" .-> mgmt
```

Full addressing, VLAN plan and VM ID scheme: [docs/network-plan.md](docs/network-plan.md).

## Status

| Stage | Scope | Status |
|---|---|---|
| 1 | Proxmox baseline, VLAN-aware bridge, cloud-init golden image, control node, RBAC, verified TLS, Terraform provisioning | done |
| 2 | OPNsense edge firewall: inter-VLAN routing, NAT, DHCP, rules as code | in progress |
| 3 | Active Directory, DNS, DHCP, GPO; domain-joined clients | planned |
| 4 | Docker platform: Gitea, NetBox (source of truth), reverse proxy, OpenBao (secrets) | planned |
| 5 | Internal PKI (AD CS) and mail in the DMZ (SPF, DKIM, DMARC) | planned |
| 6 | Branch site: IPsec site-to-site, OSPF/BGP with FRR, dual-ISP failover | planned |
| 7 | Monitoring and logging: Prometheus, Grafana, Alertmanager, SNMP, centralised logs, SIEM | planned |
| 8 | Network access control: 802.1X, RADIUS, remote-access VPN | planned |
| 9 | Kubernetes (k3s) with Cilium, MetalLB in BGP mode, ingress, GitOps | planned |
| 10 | Spine-leaf fabric in containerlab: VXLAN/EVPN, configs generated from NetBox | planned |
| 11 | CI/CD: Terraform and Ansible pipelines with plan review and approval, image scanning and signing, drift detection | planned |
| 12 | Security testing of every stage, with findings and fixes | planned |

## Stack

| Layer | Tools |
|---|---|
| Virtualisation | Proxmox VE 9.2 (KVM/QEMU, LVM-thin), Ubuntu 24.04 cloud images, cloud-init |
| Provisioning | Terraform, `bpg/proxmox` provider |
| Configuration | Ansible, ansible-lint |
| Network | Linux VLAN-aware bridges, OPNsense, FRR, containerlab |
| Identity and secrets | Proxmox RBAC with scoped API tokens; Active Directory and OpenBao from stages 3-4 |

## Repository layout

```
salvo-infra/
├── terraform/
│   └── envs/
│       └── lab/          root module: provider, data sources, VM definitions
├── docs/
│   ├── network-plan.md   naming, VLANs, addressing, VM IDs
│   ├── runbooks/         build, verification and rollback procedures
│   ├── decisions/        Architecture Decision Records
│   ├── stages/           per-stage record: scope, code as committed, verification
│   ├── risk-register.md  accepted risks with removal targets
│   └── lessons-learned.md
└── README.md
```

`ansible/` (inventory, roles, playbooks) and `terraform/modules/` are added with stage 2.

## Security model

- **No secrets in Git.** API credentials are read from environment variables; from stage 4 they come from OpenBao.
  Terraform state and saved plans are never committed.
- **No workstation-specific values in Git.** SSH public keys live in a gitignored `*.local.auto.tfvars`; an `.example` file documents the format.
- **Least privilege.** Terraform uses a privilege-separated Proxmox API token with custom roles, scoped to one resource pool,
  one bridge, the template and the storages it needs. It cannot see the control node.
- **Verified TLS.** The Proxmox CA is trusted after an out-of-band fingerprint check; insecure mode is never used.
- **Named accounts.** Human admins use named accounts with sudo and key-only SSH; `root` is break-glass only.
- **Reviewed changes.** Only saved, reviewed Terraform plans are applied.

Details: [ADR-0002](docs/decisions/0002-privilege-separated-api-token.md), [ADR-0003](docs/decisions/0003-verified-tls.md),
[ADR-0005](docs/decisions/0005-public-repository-guardrails.md).

## Usage

Prerequisites: the bootstrap in runbooks [01](docs/runbooks/01-proxmox-host.md) to [06](docs/runbooks/06-ssh-hardening.md)
(Proxmox host, template 9000, control node, RBAC, CA trust).

```bash
# credentials (never committed)
source ~/.secrets/proxmox.env        # PROXMOX_VE_ENDPOINT, PROXMOX_VE_API_TOKEN

cd terraform/envs/lab
cp keys.local.auto.tfvars.example keys.local.auto.tfvars   # add your SSH public key(s)

terraform init
terraform fmt -check && terraform validate
terraform plan -out=change.tfplan
terraform apply change.tfplan
```

Procedure and plan review rules: [runbook 07](docs/runbooks/07-terraform-first-vm.md).

## Conventions

- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/): `feat`, `fix`, `docs`, `chore`, `refactor`, with a scope, e.g. `feat(terraform): …`.
- Provider versions are pinned with `~>`; `.terraform.lock.hcl` is committed.
- Every shortcut is recorded in the [risk register](docs/risk-register.md) with the stage that removes it.
