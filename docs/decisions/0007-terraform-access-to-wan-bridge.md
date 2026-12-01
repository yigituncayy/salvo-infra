# ADR-0007: Terraform may attach interfaces to the WAN bridge

**Status:** accepted, 2026-11-27. Amends [ADR-0002](0002-privilege-separated-api-token.md).

## Context
The edge firewall fw01 needs its WAN interface on `vmbr0`. ADR-0002 scoped the Terraform token to `vmbr1` only, so the
firewall cannot be provisioned through code. Options:
1. build fw01 manually and keep automation off `vmbr0`;
2. grant the existing token `SDN.Use` on `vmbr0`;
3. a separate token and Terraform root module for the edge, with its own state.

## Decision
Option 2. `TF-Network` is granted on `/sdn/zones/localnetwork/vmbr0` to `terraform@pve` and to `terraform@pve!ops01`
(both are required under privilege separation).

Option 1 would leave the most security-relevant system as the only one outside version control.
Option 3 limits the blast radius best but adds a second credential and state for a single VM; it is reassessed in stage 6,
when a second firewall is introduced.

## Consequences
- Proxmox authorises bridge use per bridge, not per VM. Any VM in pool `salvo` can now be placed on `vmbr0`,
  bypassing the firewall. Accepted as R-08 ([risk register](../risk-register.md)).
- Interim control: only saved, reviewed plans are applied; `bridge = "vmbr0"` outside a firewall resource is rejected in review.
- Final control: a policy check in the CI pipeline (stage 11) fails any plan that attaches a non-firewall VM to `vmbr0`.
