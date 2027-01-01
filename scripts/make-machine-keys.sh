# Makes a machine's own keys: make-machine-keys <machine>
#
# keys/<machine>.pub  locks passwords so that this machine can open them
# keys/<machine>.age  its private keys, which only the master and recovery keys open

machine=${1:?usage: make-machine-keys <machine>}

[ -f keys/master.pub ] || {
  echo "Run this in the dotfiles folder, after make-master-key."
  exit 1
}
[ ! -e "keys/$machine.age" ] || {
  echo "$machine already has keys."
  exit 1
}

# Laid out like the machine's own disk. Kept in memory, never on this computer's disk.
files=$(mktemp -d -p "$XDG_RUNTIME_DIR")
trap 'rm -rf "$files"' EXIT
mkdir -p "$files/etc/ssh" "$files/var/lib/sops-nix"

ssh-keygen -q -t mldsa44-ed25519 -N "" -C "$machine" -f "$files/etc/ssh/ssh_host_mldsa44_ed25519_key"
age-keygen -pq -o "$files/var/lib/sops-nix/key.txt" 2>/dev/null

age-keygen -y "$files/var/lib/sops-nix/key.txt" >"keys/$machine.pub"
tar -c -C "$files" etc var | age -R keys/master.pub -R keys/recovery.pub -o "keys/$machine.age"
echo "Made keys/$machine.pub and keys/$machine.age. Both are safe to commit."
