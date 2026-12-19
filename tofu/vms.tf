# One VM per service, all booting from the shared NixOS base image.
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

# The base image, downloaded once onto the node. The `local` storage must allow
# the "Import" content type (Datacenter > Storage > local > Content).
resource "proxmox_download_file" "vm_base" {
  node_name    = var.node_name
  datastore_id = "local"
  content_type = "import"
  url          = "https://github.com/ColinLeftwich/dotfiles/releases/download/latest/vm-base.qcow2"
  file_name    = "vm-base.qcow2"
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
    import_from  = proxmox_download_file.vm_base.id
    interface    = "virtio0"
    size         = each.value.disk
    discard      = "on"
  }

  boot_order = ["virtio0"]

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
    import_from  = proxmox_download_file.vm_base.id
    interface    = "virtio0"
    size         = 10
    discard      = "on"
  }

  boot_order = ["virtio0"]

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
