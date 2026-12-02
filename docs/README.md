# Salvo Logistics: infrastructure documentation

Reference infrastructure for Salvo Logistics, a fictional mid-size logistics company, built on Proxmox VE and managed as code.
Principles: named admins, least privilege, verified TLS, no secrets in Git, accepted risks tracked with an owner and an end date.

## Where things stand

| Stage | Content | Status |
|---|---|---|
| 1 | Core platform and automation base: Proxmox, VLAN-aware bridge, cloud-init template, control node `ops01`, Terraform | **done** |
| 2 | Edge firewall: segmentation, zone policy, NAT, DHCP, admin VPN, managed with Ansible | built and tested; MFA and key passphrase open |
| 3 | Identity: Active Directory, DNS, DHCP | planned |
| 4 | Docker services and secrets: Gitea, NetBox, OpenBao | planned |
| 5-12 | PKI and mail, WAN, monitoring, NAC, Kubernetes, DC fabric, CI/CD, security testing | planned |

## Documents

| Document | What it answers |
|---|---|
| [stages/](stages/) | Per-stage record: scope, build sequence, code as committed, verification, decisions |
| [network-plan.md](network-plan.md) | Naming, VLANs, addressing, VM ID scheme |
| [ipam/](ipam/) | Prefixes and IP address assignments as CSV; NetBox import format, source of truth until stage 4 |
| [runbooks/](runbooks/) | Build, verification and rollback procedures |
| [decisions/](decisions/) | Architecture Decision Records |
| [risk-register.md](risk-register.md) | Accepted risks and their removal targets |
| [lessons-learned.md](lessons-learned.md) | Non-obvious platform behaviour found during the build |

## Runbooks

1. [Proxmox VE host baseline](runbooks/01-proxmox-host.md)
2. [Ubuntu cloud-init template (VM 9000)](runbooks/02-cloud-init-template.md)
3. [ops01: IaC control node](runbooks/03-ops01-control-node.md)
4. [Proxmox access control](runbooks/04-proxmox-rbac.md)
5. [Verified TLS to the Proxmox API](runbooks/05-tls-trust.md)
6. [SSH access and hardening](runbooks/06-ssh-hardening.md)
7. [Provisioning VMs with Terraform](runbooks/07-terraform-first-vm.md)
8. [fw01: OPNsense edge firewall](runbooks/08-fw01-provisioning.md)
9. [Managing fw01 with Ansible](runbooks/09-ansible-fw01.md)

## Stage records

1. [Stage 1: Core platform and automation base](stages/stage-01-core-platform.md)
2. [Stage 2: Edge firewall](stages/stage-02-edge-firewall.md)

## Conventions

- Privileged commands run through `sudo` from named accounts; `root` is break-glass only.
- No secrets, keys or machine-specific values are ever committed. See [ADR-0005](decisions/0005-public-repository-guardrails.md).
