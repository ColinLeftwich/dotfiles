# Creates a VM on Proxmox and installs it: create-vm <machine>
#
# The VM has to be in vms/main.tf and have its keys (make-machine-keys). Shows
# what will change on Proxmox and asks first.

machine=${1:?usage: create-vm <machine>}

[ -f "keys/$machine.age" ] || {
  echo "$machine has no keys. Run this in the dotfiles folder, after make-machine-keys."
  exit 1
}

set -a
# shellcheck source=/dev/null
. ~/core/proxmox.env
set +a
export SSL_CERT_FILE=~/core/proxmox-ca.pem

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp vms/main.tf "$work"

tofu -chdir="$work" init >/dev/null
# Only this VM. Without -target, a VM missing from the list would be deleted.
tofu -chdir="$work" apply -state="$HOME/core/vms.tfstate" -target="proxmox_virtual_environment_vm.vm[\"$machine\"]"
address=$(tofu -chdir="$work" output -state="$HOME/core/vms.tfstate" -json addresses | jq -re ".\"$machine\"") || {
  echo "$machine has no address. Is it in vms/main.tf?"
  exit 1
}

install-vm "$machine" "$address"
