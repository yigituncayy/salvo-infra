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
