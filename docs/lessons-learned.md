# Lessons learned

## 1. Node certificate kept a wrong FQDN after the hostname fix

- **Symptom:** after correcting `/etc/hosts` and running `pvecm updatecerts --force`, the CN and SAN of `pve-ssl.pem`
  still carried the installer-time domain.
- **Diagnosis:** `notBefore` changed between runs, so the certificate was reissued and the input was wrong, not the process.
  Proxmox derives the certificate FQDN from the node name plus the **search domain in `/etc/resolv.conf`**, not from `hostname -f`.
- **Fix:** correct the search domain, reissue, restart `pveproxy`; verify CN/SAN and the issuer.
- **Takeaway:** the same identity is stored in several places (`/etc/hosts`, `resolv.conf`, certificates). Certificate timestamps
  separate "not regenerated" from "regenerated from wrong input".

## 2. Terraform name resolution failed although curl had worked earlier

- **Symptom:** `lookup pve.salvo.internal on 127.0.0.53:53: no such host` from the provider.
- **Diagnosis:** `getent hosts` → `/etc/hosts` content → reboot history. A reboot had let cloud-init (`manage_etc_hosts: true`)
  regenerate `/etc/hosts`, dropping the static entry.
- **Fix:** place the entry in `/etc/cloud/templates/hosts.debian.tmpl`, which cloud-init renders from.
- **Takeaway:** on cloud-init hosts, check whether a file is managed before changing it; manual edits to managed files do not survive a boot.

## 3. First-boot upgrade blocks cloud-init on an isolated VLAN

- **Symptom:** `cloud-init status` → `running` / `degraded`; `Ign:` lines for the Ubuntu archive in `cloud-init-output.log`.
- **Cause:** Proxmox-generated cloud-init user-data upgrades packages on first boot; VLAN 10 has no egress until the firewall stage.
- **Resolution:** accepted until stage 2. Isolated segments: `ciupgrade 0` on the VM and an internal package mirror.

## 4. Valid pool role, still 403 on VM creation

- **Symptom:** creating fw01 from scratch failed twice although the token held all VM privileges on its pool:
  `403 Permission check failed (/, Sys.Modify)`, then `403 Permission check failed (/vms/101, VM.Config.Options)`.
  A clean `terraform plan` gave no warning; permissions are only evaluated on write.
- **Diagnosis:** isolated by removing settings one at a time, then confirmed in the source on the node
  (`PVE/API2/Qemu.pm`, `PVE/GuestHelpers.pm`):
  - `startup` is checked against `Sys.Modify` on `/` because boot order is host behaviour;
  - `assert_tag_permissions` checks `/vms/<id>` with no pool (`check_vm_perm(..., undef, ...)`) before the VM exists and
    before it joins the pool, so pool-scoped rights do not apply. Clones never hit this path.
- **Fix:** boot order is owned by the platform admin (`qm set --startup`, `ignore_changes = [startup]`); VMs created
  from scratch are applied without tags first and tagged in a second, in-place apply. No privilege was widened.
- **Takeaway:** a 403 names the exact path and privilege; with an open-source platform the check itself can be read and the
  root cause proven before choosing a fix. Widening the role would have hidden the cause and broken least privilege.

## 5. VPN handshake answered but never received (reply-to)

- **Symptom:** WireGuard client on the WAN subnet: `0 B received`. fw01 `wg show`: correct peer key, bytes received
  *and* sent. The firewall answered every handshake, but the answers never arrived.
- **Cause:** pf adds `reply-to <WAN gateway>` to pass rules on interfaces with a gateway, so replies are sent to the gateway's
  MAC, not to the on-link client. Correct for internet clients and multi-WAN; wrong for a client on the WAN subnet.
- **Fix:** reply-to disabled on that rule only, then **state table reset**. The existing UDP state kept the old
  reply-to, and WireGuard reuses the same 5-tuple, so the rule change alone did nothing.
- **Takeaway:** byte counters on both ends locate a one-way failure in minutes. In pf, a rule change does not alter
  established states; reset or kill them after changing routing-related rule options.

## 6. API accepted an address and ignored it

- **Symptom:** interfaces created through the OPNsense API existed without their IPv4 address. No request failed.
- **Cause:** the assignment endpoint exists since 26.7, but its address fields only since 26.7.6. The older model drops unknown
  fields without an error. The request had been written against the source of a newer point release than the one installed.
- **Fix:** firmware update; the playbook now refuses to run against a version without the field and asserts the result.
- **Takeaway:** an API success code confirms that the request was accepted, not that the state was reached. Read the state back
  after writing it, and check API documentation or source at the exact installed version.
