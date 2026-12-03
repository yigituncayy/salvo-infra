# Domain controller of corp.salvo.internal. Windows Server 2025 Core, installed from ISO.
resource "proxmox_virtual_environment_vm" "dc01" {
  name        = "dc01"
  description = "Salvo domain controller (AD DS, DNS, DHCP). Managed by Terraform."
  node_name   = "pve"
  vm_id       = 102
  pool_id     = "salvo"
  tags        = ["terraform", "windows", "ad", "vlan20"]

  on_boot         = true
  keyboard_layout = "tr"
  machine         = "q35"
  bios            = "ovmf"

  # Boot order is set by the platform admin on pve (runbook 08, section 2.1).
  lifecycle {
    ignore_changes = [startup]
  }

  operating_system {
    type = "win11"
  }

  agent {
    enabled = true
  }

  cpu {
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = 3072
  }

  scsi_hardware = "virtio-scsi-single"

  efi_disk {
    datastore_id      = "local-lvm"
    type              = "4m"
    pre_enrolled_keys = true
  }

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 60
    discard      = "on"
    ssd          = true
  }

  cdrom {
    file_id   = "none"
    interface = "ide2"
  }

  boot_order = ["scsi0", "ide2"]

  network_device {
    bridge  = "vmbr1"
    model   = "virtio"
    vlan_id = 20
  }
}
