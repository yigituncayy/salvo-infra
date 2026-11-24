# Connection settings come from environment variables, never from code:
#   PROXMOX_VE_ENDPOINT  = https://pve.salvo.internal:8006/
#   PROXMOX_VE_API_TOKEN = terraform@pve!ops01=<secret>   (~/.secrets/proxmox.env)
# TLS is verified against the system trust store (Salvo/Proxmox CA added in step 2.7 C4).
# insecure = true is deliberately NOT set.
provider "proxmox" {}
