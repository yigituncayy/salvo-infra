# Read-only checks: prove Terraform can reach Proxmox with the token.

data "proxmox_version" "pve" {}

data "proxmox_virtual_environment_vms" "visible" {
  node_name = "pve"
}
