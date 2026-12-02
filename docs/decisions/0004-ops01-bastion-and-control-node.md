# ADR-0004: ops01 is the automation control node and the bastion

**Status:** accepted, 2026-11-23. The bastion role ended on 2026-12-02: administrators use the VPN ([ADR-0008](0008-admin-vpn.md)). The control node role is unchanged.

## Context
Ansible cannot run as a control node on Windows. WSL2 needs Hyper-V, which breaks the nested
virtualisation the platform depends on. The admin workstation has no route into the internal VLANs.

## Decision
One Ubuntu VM, ops01 (VM 100), holds Terraform, Ansible and Git, and is the bastion into the VLANs.
Admins reach internal hosts with `ssh -J` (ProxyJump) through ops01. No route from the workstation network into the VLANs is added.

## Consequences
- Private keys stay on the workstation; ops01 only forwards the encrypted session.
- One controlled, logged entry point into the management network.
- ops01 is dual-homed (vmbr0 and VLAN 10) until OPNsense routes VLAN 10 (risk R-02).
- Automation (Ansible) will get its own key on ops01: one identity per actor, never shared with a person.
