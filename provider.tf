provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure

  # Snippets (cloud-init user-data) can only be uploaded over SSH.
  ssh {
    agent    = true
    username = var.proxmox_ssh_username

    node { # <-- add these 4 lines
      name    = var.proxmox_node
      address = "100.71.159.108"
    }
  }
}
