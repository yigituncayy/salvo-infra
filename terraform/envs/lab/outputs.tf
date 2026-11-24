output "proxmox_version" {
  description = "Proxmox VE version reported by the API"
    value       = data.proxmox_version.pve.version
}

output "visible_vms" {
  description = "VMs the terraform token is allowed to see (least privilege check)"
  value       = [for vm in data.proxmox_virtual_environment_vms.visible.vms : "${vm.vm_id} ${vm.name}"]
}
