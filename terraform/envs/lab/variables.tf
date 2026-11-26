variable "admin_user" {
  description = "Admin account that cloud-init creates on new VMs"
  type        = string
  default     = "sansiyigit"
}

variable "ssh_public_keys" {
  description = "Public SSH keys allowed to log in as the admin user (public keys only, never private)"
  type        = list(string)
}
