output "vm_details" {
  description = "Homelab VM configuration"

  value = {
    for name, vm in local.vms : name => {
      vm_id     = proxmox_virtual_environment_vm.ubuntu[name].vm_id
      hostname  = vm.hostname
      ip        = vm.ip
      cores     = vm.cores
      memory_mb = vm.memory
      disk_gb   = vm.disk_size
      ssh       = "ssh ${var.vm_username}@${vm.ip}"
    }
  }
}
