# Installs a VM from this repo, with its own keys: install-vm <machine> <address>
# The VM must have been started from the installer disc.

machine=${1:?usage: install-vm <machine> <address>}
address=${2:?usage: install-vm <machine> <address>}

[ -f "keys/$machine.age" ] || {
  echo "$machine has no keys. Run this in the dotfiles folder, after make-machine-keys."
  exit 1
}

ssh -i ~/.ssh/colin -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@$address" test -d /iso || {
  echo "$address isn't running the installer. Stopping, because installing wipes the disk."
  exit 1
}

# Laid out like the VM's own disk. Kept in memory, never on this computer's disk.
files=$(mktemp -d -p "$XDG_RUNTIME_DIR")
trap 'rm -rf "$files"' EXIT

age -d -i ~/core/master.key "keys/$machine.age" | tar -x -C "$files"
chmod 755 "$files"

nixos-anywhere --flake ".#$machine" --extra-files "$files" -i ~/.ssh/colin "root@$address"
