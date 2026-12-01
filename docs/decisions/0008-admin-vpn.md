# ADR-0008: Administrative access through a WireGuard VPN on fw01

**Status:** accepted, 2026-12-01

## Context
The firewall GUI and SSH listen only on VLAN 10 (MGMT). Reaching them through an SSH local forward via ops01 works but is
impractical for daily use. Options:
1. publish the GUI on WAN through a port forward or a WAN rule;
2. keep the SSH bastion as the only path;
3. a WireGuard remote-access VPN for administrators, terminated on fw01.

## Decision
Option 3. Instance `wg-admin` on UDP 51820 (WAN), tunnel `10.10.99.0/24`, one `/32` per admin device, split tunnel to the
management networks only. The tunnel is an assigned interface (`WG_ADMIN`) with its own rule set; access is limited to
SSH and HTTPS (alias `MGMT_ADMIN_PORTS`) and ICMP towards VLAN 10.

Option 1 exposes the management plane, the most attacked surface of perimeter devices. Option 2 remains as fallback.

## Consequences
- WAN exposure is one UDP port that does not answer unauthenticated packets.
- Per-device keys and addresses: access is revocable per device, and logs attribute traffic to a person.
- Pulled forward from stage 8 (remote access), which extends it with directory-backed identity and MFA.
- Requires `reply-to` disabled on the WAN rule while clients sit on the WAN subnet (lab underlay); see runbook 08, section 4.2.
- A separate assigned interface per tunnel keeps admin and site-to-site policy apart (stage 6).
