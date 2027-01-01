# The VMs on Proxmox. Adding one is a line in this list, then `create-vm <name>`.
locals {
  vms = {
    test = { id = 900, cores = 2, memory_mb = 2048, disk_gb = 10 }
  }
}

terraform {
  required_providers {
    proxmox = { source = "bpg/proxmox" }
  }
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each = local.vms

  name      = each.key
  vm_id     = each.value.id
  node_name = "pve"
  pool_id   = "dotfiles"
  on_boot   = true

  cpu {
    type  = "host"
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory_mb
  }

  disk {
    interface    = "virtio0"
    datastore_id = "local-lvm"
    size         = each.value.disk_gb
    discard      = "on"
  }

  network_device {
    bridge = "vmbr0"
  }

  # A new disk is empty, so the VM starts the installer. After that it starts from its disk.
  boot_order = ["virtio0", "ide2"]
  cdrom {
    interface = "ide2"
    file_id   = "local:iso/nixos-installer.iso"
  }

  operating_system {
    type = "l26"
  }

  agent {
    enabled = true
    wait_for_ip {
      ipv4 = true
    }
  }
}

output "addresses" {
  value = {
    for name, vm in proxmox_virtual_environment_vm.vm :
    name => try([for address in flatten(vm.ipv4_addresses) : address if startswith(address, "192.168.")][0], null)
  }
}
