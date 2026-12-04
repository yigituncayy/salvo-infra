# test01: first VM built by Terraform (step 2.8d). Throwaway test machine on VLAN 10.
resource "proxmox_virtual_environment_vm" "test01" {
  name        = "test01"
  description = "Managed by Terraform (salvo-infra/terraform/envs/lab). Do not edit by hand."
  tags        = ["terraform", "lab", "test", "vlan10"]
  node_name   = "pve"
  vm_id       = 200
  pool_id     = "salvo"
  on_boot     = false
  started     = false

  clone {
    vm_id = 9000
    full  = true
  }

  agent {
    enabled = true
  }

  operating_system {
    type = "l26"
  }

  cpu {
    cores = 1
    type  = "host"
  }

  memory {
    dedicated = 1024
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 10
    discard      = "on"
    ssd          = true
  }

  network_device {
    bridge  = "vmbr1"
    vlan_id = 10
  }

  serial_device {}

  vga {
    type = "serial0"
  }

  initialization {
    datastore_id = "local-lvm"

    ip_config {
      ipv4 {
        address = "10.10.10.30/24"
        gateway = "10.10.10.1"
      }
    }

    dns {
      domain  = "salvo.internal"
      servers = ["10.10.10.1"]
    }

    user_account {
      username = var.admin_user
      keys     = var.ssh_public_keys
    }
  }
}
