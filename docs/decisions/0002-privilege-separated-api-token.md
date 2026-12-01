# ADR-0002: Terraform uses a privilege-separated API token on a service account

**Status:** accepted, 2026-11-23. Amended by [ADR-0007](0007-terraform-access-to-wan-bridge.md) (vmbr0 access).

## Context
Terraform needs to create VMs through the Proxmox API. Options:
1. log in as `root@pam` or a named admin;
2. a service account `terraform@pve` with a password;
3. a service account with an API token.

## Decision
Option 3: user `terraform@pve` without a password, owning the token `terraform@pve!ops01` with
**privilege separation** on, a 90-day expiry, and custom roles (TF-VM, TF-Datastore, TF-Template, TF-Network, TF-Node)
granted only on the paths Terraform needs: pool `salvo`, the two storages, template 9000, bridge `vmbr1`, node `pve`.

## Consequences
- Effective rights of the token = user's rights ∩ token's rights. A second token (for example a read-only one for CI plans)
  can get fewer rights under the same user, and each token is revoked or rotated on its own.
- The token cannot see or touch ops01 (VM 100). A stolen token cannot destroy the control node.
  (Originally also no access to `vmbr0`; changed by ADR-0007.)
- Tokens are not affected by MFA; they are protected by secrecy, scope and expiry instead.
- The token must be rotated before it expires ([runbook 04](../runbooks/04-proxmox-rbac.md)).
