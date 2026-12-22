# Generates the Ansible inventory from the VMs defined in vm.tf (local.vms).
# Works for any keys in local.vms: each key becomes an Ansible group.

variable "ansible_user" {
  description = "SSH user created by cloud-init on the VMs"
  type        = string
  default     = "ubuntu"
}

resource "local_file" "ansible_inventory" {
  filename = "${path.module}/../ansible-homelab/inventory.ini"

  content = templatefile("${path.module}/inventory.ini.tftpl", {
    ansible_user = var.ansible_user
    vms = {
      for key, vm in local.vms : key => {
        hostname = vm.hostname
        ip       = vm.ip
      }
    }
  })

  file_permission      = "0644"
  directory_permission = "0755"

  # Write the inventory only after the VMs exist and the guest agent has reported in
  depends_on = [proxmox_virtual_environment_vm.ubuntu]
}