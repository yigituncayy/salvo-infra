output "proxmox_version" {
  description = "Proxmox VE version reported by the API"
  value       = data.proxmox_version.pve.version
}

output "visible_vms" {
  description = "VMs the terraform token is allowed to see (least privilege check)"
  value       = [for vm in data.proxmox_virtual_environment_vms.visible.vms : "${vm.vm_id} ${vm.name}"]
}


output "test01_ipv4" {
  description = "IPv4 addresses reported by the guest agent, one list per interface"
  value       = proxmox_virtual_environment_vm.test01.ipv4_addresses
}
