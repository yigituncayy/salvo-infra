# Runbook 07: Provisioning VMs with Terraform

| | |
|---|---|
| Root module | `terraform/envs/lab` |
| Provider | `bpg/proxmox`, pinned with `~>` in `versions.tf`; checksums in `.terraform.lock.hcl` |
| Credentials | `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN` from the environment ([runbook 03](03-ops01-control-node.md)) |
| State | local, not committed; remote backend with locking in stage 11 |

## Layout

| File | Content | Committed |
|---|---|---|
| `versions.tf`, `providers.tf` | version constraints; empty provider block (environment-driven) | yes |
| `main.tf` | data sources: API version, VMs visible to the token | yes |
| `variables.tf` | `admin_user`, `ssh_public_keys` | yes |
| `vm_test01.tf` | reference VM | yes |
| `keys.local.auto.tfvars` | workstation-specific public keys | no (`.example` committed) |
| `*.tfstate*`, `*.tfplan` | state and saved plans | no |

## Reference VM: test01

VM 200, full clone of 9000, pool `salvo`, 1 vCPU (`host`), 1 GiB, 10 GiB `scsi0` (`discard`, `ssd`, `virtio-scsi-single`),
`vmbr1` tag 10, `10.10.10.30/24` without gateway, key-only admin user via cloud-init. Hardware matches the template exactly.

## Change procedure

```bash
terraform fmt -check && terraform validate
terraform plan -out=change.tfplan
terraform show change.tfplan | grep -E '^\s+[~-]'     # review every modification and removal
terraform apply change.tfplan
```

Only saved, reviewed plans are applied. The summary line (`X to add, Y to change, Z to destroy`) is checked before approval.

## Plan semantics observed on this platform

| Change | Plan | Impact |
|---|---|---|
| tags, description | `~` in-place | none |
| out-of-band edit (`qm set 200 --tags …`) | "Objects have changed outside of Terraform", then `~` reverting it | manual changes are overwritten on the next apply |
| `vm_id` | `-/+`, `# forces replacement` | VM and disk destroyed and recreated |
| `terraform destroy` + `apply` | full rebuild | identical VM in about 2 minutes |

Out-of-band changes are not permitted on Terraform-managed VMs; the VM description states this. A scheduled drift check
(`terraform plan -detailed-exitcode`) is part of the CI design (stage 11).

## Rebuild and SSH host keys

A rebuilt guest generates new host keys. Clients remove only the affected entries (`ssh-keygen -R <ip>`, `ssh-keygen -R <name>`)
when the rebuild is the documented cause; an unexplained host-key change is treated as an incident.

## Known limitation until stage 2

Proxmox-generated cloud-init user-data enables a first-boot package upgrade (`ciupgrade`, default on). On VLAN 10, which has no
egress yet, cloud-init stays in `running`/`degraded` until apt times out; the guest is usable meanwhile. Resolved by the firewall
stage; isolated segments will use `ciupgrade 0` and an internal package mirror.
