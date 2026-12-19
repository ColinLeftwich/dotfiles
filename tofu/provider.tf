# Credentials are never written here: the repo is public.
# The provider reads them from the environment:
#   PROXMOX_VE_ENDPOINT   e.g. https://<host>:8006/
#   PROXMOX_VE_API_TOKEN  user@realm!tokenid=secret, taken from sops/Bitwarden
#                         at run time (see README.md)
# No SSH block: downloading files and importing disks with import_from both go
# through the Proxmox API.
provider "proxmox" {}
