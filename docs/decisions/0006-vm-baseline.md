# ADR-0006: VM baseline and ID scheme

**Status:** accepted, 2026-11-24

## Context
Clones must match their template, or Terraform keeps "correcting" them. Choices are needed for clone type, CPU model and IDs.

## Decision
- **Full clones**, not linked clones: a VM never depends on the template's disk.
- **CPU type `host`**: best performance; acceptable on a single node. A cluster with mixed CPUs would use a baseline model such
  as `x86-64-v2-AES` to allow live migration.
- VirtIO NIC, `virtio-scsi-single` controller, disk on `scsi0` with `discard=on` and `ssd=1` (thin pool space is returned).
- Serial console (`serial0`, `vga serial0`), guest agent enabled.
- VM IDs: 100-199 core and management, 200-299 tests, 9000-9999 templates.

## Consequences
- Moving to a multi-node cluster means changing the CPU type, which is a reboot per VM.
- The ID tells an operator the role of a VM at a glance.
