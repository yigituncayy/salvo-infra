# salvo-infra

Infrastructure as Code for **Salvo Logistics**, a fictional company I build as a
corporate-grade home lab: Proxmox, Terraform, Ansible, OPNsense, Active Directory,
monitoring, Kubernetes, CI/CD.

- `terraform/` VMs and containers on Proxmox (bpg/proxmox provider)
- `ansible/` configuration after first boot
- `docs/` network plan, decisions, runbooks

No secrets are stored in this repository. Credentials come from environment
variables and, from stage 4, from OpenBao.
