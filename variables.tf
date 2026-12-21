# ---------- Proxmox ----------
variable "proxmox_endpoint" {
  description = "Proxmox API endpoint"
  type        = string
  sensitive   = true
}

variable "proxmox_api_token" {
  description = "Proxmox API token"
  type        = string
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Allow self-signed Proxmox certificate"
  type        = bool
  default     = true
}

variable "proxmox_ssh_username" {
  description = "SSH user on the Proxmox host (used to upload snippets)"
  type        = string
  default     = "root"
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
  default     = "pve"
}

variable "vm_bridge" {
  description = "Proxmox network bridge"
  type        = string
  default     = "vmbr0"
}

variable "vm_storage" {
  description = "Storage for VM disks and cloud-init drives"
  type        = string
  default     = "local-lvm"
}

variable "file_storage" {
  description = "File storage for the cloud image (needs 'Import' content) and snippets (needs 'Snippets' content)"
  type        = string
  default     = "local"
}

# ---------- Ubuntu image ----------
variable "ubuntu_image_url" {
  description = "Ubuntu cloud image (qcow2) URL"
  type        = string
  default     = "https://cloud-images.ubuntu.com/releases/26.04/release/ubuntu-26.04-server-cloudimg-amd64.img"
}

variable "ubuntu_image_file_name" {
  description = "File name on Proxmox; must end in .qcow2 for the 'import' content type"
  type        = string
  default     = "ubuntu-26.04-server-cloudimg-amd64.qcow2"
}

# ---------- Guest OS ----------
variable "vm_username" {
  description = "Default login user created by cloud-init"
  type        = string
  default     = "ubuntu"
}

variable "vm_password_hash" {
  description = "SHA-512 password hash for the login user (console/sudo), e.g. from: openssl passwd -6"
  type        = string
  sensitive   = true
}

variable "ssh_public_key_file" {
  description = "Path to the SSH public key authorised on every VM"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "timezone" {
  description = "Guest timezone"
  type        = string
  default     = "Asia/Kuala_Lumpur"
}

# ---------- Tailscale ----------
variable "tailscale_auth_key" {
  description = "Tailscale auth key (reusable, ideally tagged + pre-approved)"
  type        = string
  sensitive   = true
}

variable "tailscale_extra_args" {
  description = "Extra flags for 'tailscale up', e.g. \"--ssh --advertise-tags=tag:homelab\""
  type        = string
  default     = ""
}
