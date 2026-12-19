terraform {
  required_version = ">= 1.6"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Pinned exactly; bump on purpose and re-run `tofu init -upgrade`.
      version = "0.127.0"
    }
  }
}
