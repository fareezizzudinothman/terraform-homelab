locals {
  network = {
    cidr    = 24
    gateway = "192.168.0.1"
    dns     = ["192.168.0.1"]
  }

  vms = {
    webserver = {
      vm_id     = 200
      hostname  = "webserver-01"
      ip        = "192.168.0.200"
      cores     = 2
      memory    = 3072
      disk_size = 50
    }

    ansible = {
      vm_id     = 201
      hostname  = "ansible-01"
      ip        = "192.168.0.201"
      cores     = 1
      memory    = 1024
      disk_size = 20
    }

    ftp = {
      vm_id     = 202
      hostname  = "ftp-01"
      ip        = "192.168.0.202"
      cores     = 1
      memory    = 1024
      disk_size = 30
    }
  }

  ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_file)))

  # Rendered cloud-config per VM, with userdata.sh embedded
  user_data = {
    for name, vm in local.vms : name => templatefile("${path.module}/cloud-init/user-data.yaml.tftpl", {
      hostname       = vm.hostname
      username       = var.vm_username
      password_hash  = var.vm_password_hash
      ssh_public_key = local.ssh_public_key
      timezone       = var.timezone
      userdata_b64 = base64encode(templatefile("${path.module}/cloud-init/userdata.sh", {
        hostname             = vm.hostname
        tailscale_auth_key   = var.tailscale_auth_key
        tailscale_extra_args = var.tailscale_extra_args
      }))
    })
  }
}
