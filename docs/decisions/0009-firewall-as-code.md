# ADR-0009: fw01 is configured with Ansible through the OPNsense API

**Status:** accepted, 2026-12-02

## Context
Terraform builds the fw01 VM but does not configure the system inside it. Options for the firewall configuration:
1. the web GUI, with configuration backups;
2. templating `config.xml` over SSH;
3. Ansible with the `oxlorg.opnsense` collection, through the API.

## Decision
Option 3. Playbooks run on ops01 as the API user `svc-ansible`. Its group holds only the privileges the playbooks use and accepts
logins only from ops01. TLS is verified against an interim CA on fw01.

Option 1 leaves no reviewable history of intent. Option 2 bypasses input validation and needs root on the firewall.

## Consequences
- The GUI is used for bootstrap, verification and break-glass. Changes made there appear as drift in a check run.
- Privileges grow with the playbooks and are listed in [runbook 09](../runbooks/09-ansible-fw01.md).
- The collection is pinned to an unreleased commit until a release for OPNsense 26.7 exists (R-11).
- Settings the collection does not cover are sent through its generic API module or documented as manual.
