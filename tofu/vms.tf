# One VM per service. Each starts with an empty disk and the installer ISO;
# nixos-anywhere then installs the VM's own config onto the disk.
# Adding a VM is one entry in local.vms.

variable "node_name" {
  description = "Proxmox node to create everything on."
  type        = string
  default     = "pve"
}

locals {
  # DRAFT sizes: RAM is tight on a 16 GB host. Stage-one VMs plus `test` add
  # up to 12 800 MiB (12.5 GiB), leaving about 3 GiB for Proxmox itself.
  # memory = MiB, disk = GB, cores = vCPUs (host has 4 cores / 8 threads).
  vms = {
    garage      = { vm_id = 101, memory = 1024, cores = 1, disk = 20 }
    monitoring  = { vm_id = 102, memory = 2048, cores = 2, disk = 30 }
    syncthing   = { vm_id = 103, memory = 1024, cores = 1, disk = 20 }
    immich      = { vm_id = 104, memory = 4096, cores = 2, disk = 40 }
    paperless   = { vm_id = 105, memory = 2048, cores = 2, disk = 20 }
    calibre-web = { vm_id = 106, memory = 1024, cores = 1, disk = 10 }
    anki        = { vm_id = 107, memory = 512, cores = 1, disk = 10 }
  }
}

# The generic installer ISO from CI, downloaded once onto the node.
resource "proxmox_download_file" "installer" {
  node_name    = var.node_name
  datastore_id = "local"
  content_type = "iso"
  url          = "https://github.com/ColinLeftwich/dotfiles/releases/download/latest/installer.iso"
  file_name    = "nixos-installer.iso"
}

resource "proxmox_virtual_environment_vm" "service" {
  for_each = local.vms

  node_name = var.node_name
  vm_id     = each.value.vm_id
  name      = each.key
  tags      = sort(["nixos", each.key])
  on_boot   = true

  agent {
    enabled = true
  }

  cpu {
    type  = "host"
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    datastore_id = "local-lvm"
    interface    = "virtio0"
    size         = each.value.disk
    discard      = "on"
  }

  # The empty disk doesn't boot, so the first boot falls through to the
  # installer; once installed, the disk boots first.
  boot_order = ["virtio0", "ide2"]

  cdrom {
    file_id   = proxmox_download_file.installer.id
    interface = "ide2"
  }

  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  operating_system {
    type = "l26"
  }

  watchdog {
    enabled = true
    model   = "i6300esb"
    action  = "reset"
  }

  # Retiring a VM is a deliberate step, never a side effect of a plan.
  lifecycle {
    prevent_destroy = true
  }
}

# Throwaway VM for the assumption tests. Same settings, but it may be
# destroyed: delete this block (or `tofu destroy -target`) when done.
resource "proxmox_virtual_environment_vm" "test" {
  node_name = var.node_name
  vm_id     = 900
  name      = "test"
  tags      = ["nixos", "test"]
  on_boot   = true

  agent {
    enabled = true
  }

  cpu {
    type  = "host"
    cores = 1
  }

  memory {
    dedicated = 1024 # DRAFT, counted in the 12 800 MiB total above
  }

  disk {
    datastore_id = "local-lvm"
    interface    = "virtio0"
    size         = 10
    discard      = "on"
  }

  # The empty disk doesn't boot, so the first boot falls through to the
  # installer; once installed, the disk boots first.
  boot_order = ["virtio0", "ide2"]

  cdrom {
    file_id   = proxmox_download_file.installer.id
    interface = "ide2"
  }

  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  operating_system {
    type = "l26"
  }

  watchdog {
    enabled = true
    model   = "i6300esb"
    action  = "reset"
  }
}
