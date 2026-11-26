# Runbook 06: SSH access and hardening on pve

Policy: named admin accounts with key authentication and sudo; no password authentication over the network;
`root` key-only and reserved for break-glass and cluster functions.

## 1. Named admin

```bash
apt install -y sudo
adduser sansiyigit
usermod -aG sudo sansiyigit
install -d -m 700 -o sansiyigit -g sansiyigit /home/sansiyigit/.ssh
grep '<admin key comment>' /root/.ssh/authorized_keys > /home/sansiyigit/.ssh/authorized_keys
chown sansiyigit:sansiyigit /home/sansiyigit/.ssh/authorized_keys && chmod 600 /home/sansiyigit/.ssh/authorized_keys
```

Only the admin's key is copied. On Proxmox, `/root/.ssh/authorized_keys` links to `/etc/pve/priv/authorized_keys`, which also
holds the cluster's `root@pve` key.

**Verify:** key login as `sansiyigit`, `sudo -l`, and per-user entries in the journal (`journalctl _COMM=sudo`).

## 2. sshd policy

`/etc/ssh/sshd_config.d/10-salvo-hardening.conf`:

```
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
```

The drop-in is included before the vendor directives and sshd applies the first value it reads, so the vendor file stays untouched.
`KbdInteractiveAuthentication no` closes the PAM keyboard-interactive path, which would otherwise still accept passwords.

```bash
sudo sshd -t
sudo sshd -T | grep -Ei 'permitrootlogin|passwordauthentication|kbdinteractive'
sudo systemctl reload ssh
```

Change executed with an open session kept as fallback.

## Verification

| Test | Expected |
|---|---|
| `ssh -v sansiyigit@pve` | `Authentications that can continue: publickey`; authenticated using publickey |
| `ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password sansiyigit@pve` | `Permission denied (publickey)`, no prompt |
| `ssh root@pve` with key | accepted (break-glass) |

## Break-glass

Hypervisor console with the root password from the password manager; console logins are not governed by sshd.

## Next

The same policy will be enforced on all Linux hosts by an Ansible hardening role, with CIS-based checks.
