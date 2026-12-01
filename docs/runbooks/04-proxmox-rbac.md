# Runbook 04: Proxmox access control

Model: named human admins via a group with `Administrator` on `/`; `root@pam` is break-glass only;
automation through a privilege-separated API token scoped with custom roles ([ADR-0002](../decisions/0002-privilege-separated-api-token.md)).

## 1. Administrators

```bash
sudo pveum group add salvo-admins --comment "Salvo infrastructure administrators"
sudo pveum acl modify / --groups salvo-admins --roles Administrator
sudo pveum user add sansiyigit@pve --groups salvo-admins --comment "Named admin"
sudo pveum passwd sansiyigit@pve
```

## 2. Pool and least-privilege roles

```bash
sudo pveum pool add salvo --comment "Salvo Logistics workloads - managed by Terraform"
sudo pveum role add TF-VM -privs "VM.Allocate VM.Audit VM.Clone VM.Config.CDROM VM.Config.Cloudinit VM.Config.CPU VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.GuestAgent.Audit VM.PowerMgmt VM.Migrate Pool.Audit"
sudo pveum role add TF-Datastore -privs "Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit"
sudo pveum role add TF-Template -privs "VM.Audit VM.Clone"
sudo pveum role add TF-Network -privs "SDN.Use"
sudo pveum role add TF-Node -privs "Sys.Audit"
```

| Role | Path | Scope |
|---|---|---|
| TF-VM | `/pool/salvo` | full lifecycle of pool members only |
| TF-Datastore | `/storage/local-lvm`, `/storage/local` | disk and cloud-init volume allocation |
| TF-Template | `/vms/9000` | clone source; template is read-only to automation |
| TF-Network | `/sdn/zones/localnetwork/vmbr1` | guest NICs on the internal bridge |
| TF-Network | `/sdn/zones/localnetwork/vmbr0` | firewall WAN interfaces only, enforced by review ([ADR-0007](../decisions/0007-terraform-access-to-wan-bridge.md), R-08) |
| TF-Node | `/nodes/pve` | node status |

## 3. Service account and token

```bash
sudo pveum user add terraform@pve --comment "Service account: Terraform on ops01. Owner: sansiyigit"
sudo pveum user token add terraform@pve ops01 --privsep 1 --expire $(date -d '+90 days' +%s) \
  --comment "Terraform on ops01 - rotate every 90 days"

for entry in "/pool/salvo:TF-VM" "/storage/local-lvm:TF-Datastore" "/storage/local:TF-Datastore" \
             "/vms/9000:TF-Template" "/sdn/zones/localnetwork/vmbr1:TF-Network" \
             "/sdn/zones/localnetwork/vmbr0:TF-Network" "/nodes/pve:TF-Node"; do
  path="${entry%%:*}"; role="${entry##*:}"
  sudo pveum acl modify "$path" --users terraform@pve --roles "$role"
  sudo pveum acl modify "$path" --tokens 'terraform@pve!ops01' --roles "$role"
done
```

- `terraform@pve` has no password (no interactive login) and must stay enabled: disabling a user invalidates its tokens.
- With `privsep 1` the effective rights are the intersection of user and token ACLs. The user ACLs act as the ceiling for every
  token the account will own (e.g. a later read-only token for CI plans).
- The secret is displayed once and stored in the password manager.

## Verify

```bash
sudo pveum acl list
sudo pveum user token permissions terraform@pve ops01
```

No ACL may exist for the token on `/vms/100`. The vmbr0 ACL exists only per ADR-0007. From ops01, `GET /cluster/resources?type=vm` with the token returns
only the template and pool members.

## Token rotation (90 days)

1. Create `terraform@pve!ops01-YYYYMM` with the same ACL loop.
2. Update `~/.secrets/proxmox.env` on ops01; `terraform plan` must succeed with no changes.
3. `sudo pveum user token remove terraform@pve <previous token>`.
