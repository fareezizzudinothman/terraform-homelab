# Ubuntu cloud image, downloaded once to Proxmox and imported into each VM's disk.
# Not a template: every VM gets its own independent disk.
resource "proxmox_download_file" "ubuntu_cloud_image" {
  content_type = "import"
  datastore_id = var.file_storage
  node_name    = var.proxmox_node
  url          = var.ubuntu_image_url
  file_name    = var.ubuntu_image_file_name

  # Don't re-download (and churn VMs) when Canonical refreshes the image
  overwrite = false
}

# Per-VM cloud-init user-data snippet (uploaded over SSH)
resource "proxmox_virtual_environment_file" "user_data" {
  for_each = local.vms

  content_type = "snippets"
  datastore_id = var.file_storage
  node_name    = var.proxmox_node

  source_raw {
    data      = local.user_data[each.key]
    file_name = "${each.key}-user-data.yaml"
  }
}

resource "proxmox_virtual_environment_vm" "ubuntu" {
  for_each = local.vms

  name        = each.value.hostname
  vm_id       = each.value.vm_id
  node_name   = var.proxmox_node
  description = "Ubuntu 26.04 (cloud image) - Managed by Terraform"
  tags        = ["terraform", "ubuntu", each.key]

  started = true
  on_boot = true

  machine       = "q35"
  bios          = "seabios"
  scsi_hardware = "virtio-scsi-single"

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  # qemu-guest-agent is installed by cloud-init; Terraform waits for it to report IPs
  agent {
    enabled = true
    timeout = "15m"
  }

  disk {
    datastore_id = var.vm_storage
    interface    = "scsi0"
    import_from  = proxmox_download_file.ubuntu_cloud_image.id
    size         = each.value.disk_size
    iothread     = true
    discard      = "on"
    ssd          = true
  }

  initialization {
    datastore_id      = var.vm_storage
    interface         = "ide2"
    user_data_file_id = proxmox_virtual_environment_file.user_data[each.key].id

    ip_config {
      ipv4 {
        address = "${each.value.ip}/${local.network.cidr}"
        gateway = local.network.gateway
      }
    }

    dns {
      servers = local.network.dns
    }
  }

  network_device {
    bridge = var.vm_bridge
    model  = "virtio"
  }

  operating_system {
    type = "l26"
  }

  boot_order = ["scsi0"]

  serial_device {}

  vga {
    type = "std"
  }

  lifecycle {
    ignore_changes = [initialization[0].user_data_file_id]
  }
}
