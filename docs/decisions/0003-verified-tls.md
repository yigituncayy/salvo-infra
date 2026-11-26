# ADR-0003: Verify TLS with the Proxmox CA instead of "insecure" mode

**Status:** accepted, 2026-11-24

## Context
Proxmox serves a certificate signed by its own CA, which no client trusts by default.
The common shortcut is `insecure = true` in Terraform or `curl -k`. That turns off server authentication: anyone able to
intercept the traffic could impersonate Proxmox and collect the API token.

## Decision
Add the Proxmox CA to ops01's system trust store after comparing its SHA-256 fingerprint with the value read on pve,
fix the server certificate's name to `pve.salvo.internal`, and connect by name. `insecure` is never set.

## Consequences
- Terraform, curl, Python and apt on ops01 verify Proxmox automatically.
- Tested positive (correct name: accepted) and negative (wrong name: refused).
- Each new client must trust the CA the same way. Stage 5 replaces it with Salvo's own PKI (risk R-05).
