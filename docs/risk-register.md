# Risk register

Accepted risks, each with its mitigation and removal target.

| ID | Risk | Since | Fix | Planned removal | Status |
|---|---|---|---|---|---|
| R-01 | **No MFA:** the Proxmox GUI accounts `root@pam` and `sansiyigit@pve` have no MFA. A stolen password alone gives full access. | 2026-11-23 | TOTP on a separate phone authenticator; recovery keys in the password manager | before stage 2 ends | open, deferred by decision; the lab is not reachable from the internet |
| R-02 | **ops01 dual-homed:** ops01 has NICs on vmbr0 and on VLAN 10, a path that bypasses the future firewall | 2026-11-23 | remove `net0` once OPNsense routes VLAN 10 | stage 2 | open |
| R-03 | **Token in a file:** the Terraform API token is in a file on ops01 (owner-only, mode 600), loaded per session | 2026-11-23 | move it to OpenBao | stage 4 | open |
| R-04 | **Root SSH and password logins:** root could log in over SSH with a password | 2026-11-23 | named sudo admin; sshd drop-in: root key-only, no password or keyboard-interactive login ([runbook 06](runbooks/06-ssh-hardening.md)) | stage 1 | **closed 2026-11-24** |
| R-05 | **Proxmox self-signed CA:** the API certificate comes from Proxmox's own CA | 2026-11-23 | CA trusted on ops01 after fingerprint check; certificate name fixed ([runbook 05](runbooks/05-tls-trust.md)). Final fix: certificate from Salvo's PKI | stage 5 | mitigated |
| R-06 | **Static hosts entry:** ops01 resolves `pve.salvo.internal` from a static entry, not DNS. A manual copy can drift. cloud-init rewrites `/etc/hosts` at boot, so the entry lives in its template. | 2026-11-24 | remove it once AD DNS serves `salvo.internal` | stage 3 | open |
| R-07 | **Admin SSH key without passphrase:** the admin workstation's private key is stored unencrypted on disk. | 2026-11-24 | add a passphrase (`ssh-keygen -p`); keep an encrypted backup in the password manager | before stage 2 ends | open, deferred by decision |
| R-08 | **Automation can attach VMs to vmbr0:** the Terraform token holds `SDN.Use` on `vmbr0` to provision the firewall WAN interface. Bridge permissions are per bridge, not per VM, so any pool VM could be placed outside the firewall. | 2026-11-27 | interim: only reviewed saved plans are applied; final: CI policy check rejecting `vmbr0` outside firewall resources ([ADR-0007](decisions/0007-terraform-access-to-wan-bridge.md)) | stage 11 | open, accepted |
| R-09 | **fw01 self-signed GUI certificate:** the OPNsense GUI uses a self-signed certificate; clients cannot verify it. | 2026-11-27 | certificate from the Salvo PKI, CA distributed to admin devices | stage 5 | open |
| R-10 | **Private sources allowed on WAN:** "Block private networks" is off on fw01 WAN because the lab underlay is RFC 1918. Spoofed private sources from the underlay are not dropped by that filter. | 2026-12-01 | inherent to the lab underlay; inbound WAN stays default-deny except UDP 51820 | permanent (lab) | accepted |

