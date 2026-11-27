# Edge firewall. OPNsense installed manually from ISO (runbook 08).
# WAN on vmbr0 is permitted only for firewalls: ADR-0007, R-08.
resource "proxmox_virtual_environment_vm" "fw01" {
  name        = "fw01"
  description = "Salvo edge firewall (OPNsense). Managed by Terraform."
  node_name   = "pve"
  vm_id       = 101
  pool_id     = "salvo"
  tags      = ["terraform", "firewall", "edge"]  
 # added after creation: Proxmox checks tags on /vms/<id> before pool membership (runbook 08)

  on_boot = true
  keyboard_layout = "tr"
    # Boot order is host behaviour (Sys.Modify on /): set by the platform admin
  # on pve (runbook 08), not by automation. Terraform must not fight it.
  lifecycle {
    ignore_changes = [startup]
  }

  operating_system {
    type = "other"
  }

  agent {
    enabled = false
  }

  cpu {
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = 2048
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 20
    discard      = "on"
    ssd          = true
  }

  cdrom {
    file_id   = "local:iso/OPNsense-26.7-dvd-amd64.iso"
    interface = "ide2"
  }

  boot_order = ["scsi0", "ide2"]

  # net0 -> vtnet0 -> WAN
  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  # net1 -> vtnet1 -> LAN trunk: no vlan_id, carries all VLANs tagged
  network_device {
    bridge = "vmbr1"
    model  = "virtio"
  }
}
