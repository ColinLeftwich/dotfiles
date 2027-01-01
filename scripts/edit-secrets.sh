# Opens a machine's passwords in an editor: edit-secrets <machine>
# Asks for the master key's passphrase. The file is saved encrypted.

machine=${1:?usage: edit-secrets <machine>}

[ -f "keys/$machine.pub" ] || {
  echo "$machine has no key yet. Run this in the dotfiles folder, after make-machine-keys."
  exit 1
}

who_can_open="$(cat "keys/$machine.pub"),$(cat keys/master.pub),$(cat keys/recovery.pub)"

export SOPS_AGE_KEY_CMD="age -d $HOME/core/master.key"
sops --config <(echo "creation_rules: [{age: '$who_can_open'}]") "secrets/$machine.yaml"
