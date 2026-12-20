# provision: install one machine from the flake onto a host booted from the
# generic installer ISO. Packaged by flake.nix (writeShellApplication adds
# the shebang, strict mode and the tools). Run from the repo root:
#
#   provision <machine> --host <address> [--no-pr]
#
# Steps, each safe to rerun:
#   1. Decrypt key: reuse the machine's key from its encrypted backup in
#      keys/, or make a new one and back it up (encrypted with sops to the
#      master and recovery decrypt keys in keys/).
#   2. New key only: commit the public key and the backup on a branch and
#      open a PR for review (--no-pr: commit locally, push nothing).
#   3. Rebuild only: remove the machine's old Tailscale device, if
#      TAILSCALE_API_KEY is set.
#   4. Install with nixos-anywhere, with the decrypt key put in place as the
#      SSH host key. Refuses any host that isn't running the installer, so an
#      installed machine is never wiped.
#
# Not done here yet: adding the machine's age key to .sops.yaml (waits for
# the secrets layout), and creating the VM and finding its address (--host
# is given by hand for now).
#
# Environment: SOPS_AGE_KEY_FILE, the master or recovery decrypt key, is
# needed only to reuse an existing backup.

usage() {
  echo "usage: provision <machine> --host <address> [--no-pr]" >&2
  exit 2
}

machine=""
host=""
open_pr=1
while [ $# -gt 0 ]; do
  case "$1" in
    --host)
      host="${2:-}"
      shift 2
      ;;
    --no-pr)
      open_pr=0
      shift
      ;;
    -*) usage ;;
    *)
      [ -z "$machine" ] || usage
      machine="$1"
      shift
      ;;
  esac
done
[ -n "$machine" ] && [ -n "$host" ] || usage
[ -f flake.nix ] || {
  echo "run from the repo root" >&2
  exit 1
}
nix eval --raw ".#nixosConfigurations.$machine.config.networking.hostName" >/dev/null || {
  echo "no machine '$machine' in the flake" >&2
  exit 1
}

name="$machine-decrypt"
pub="keys/$name.pub"
backup="keys/$name.sops"
recipients="$(cat keys/master-decrypt.pub keys/recovery-decrypt.pub 2>/dev/null | paste -sd, -)" || true

# Secrets stay in RAM (tmpfs) and are removed on exit.
work="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/provision.XXXXXX")"
trap 'rm -rf "$work"' EXIT
hostkey="$work/extra/etc/ssh/ssh_host_ed25519_key"
mkdir -p "$(dirname "$hostkey")"

echo "== 1. Decrypt key ($name)"
new_key=0
if [ -f "$backup" ]; then
  echo "reusing the backup in $backup"
  sops decrypt --input-type binary --output-type binary "$backup" >"$hostkey"
  chmod 600 "$hostkey"
  cp "$pub" "$hostkey.pub"
else
  [ -n "$recipients" ] || {
    echo "keys/master-decrypt.pub and keys/recovery-decrypt.pub are missing: make the keys first" >&2
    exit 1
  }
  ssh-keygen -q -t ed25519 -N "" -C "$name" -f "$hostkey"
  mkdir -p keys
  cp "$hostkey.pub" "$pub"
  # Its own config with just the two recipients, so .sops.yaml's rules don't apply.
  printf 'creation_rules:\n  - age: "%s"\n' "$recipients" >"$work/sops.yaml"
  sops --config "$work/sops.yaml" encrypt --input-type binary --output-type json "$hostkey" >"$backup"
  new_key=1
  echo "made a new key; backed up to $backup"
fi
echo "age key (for .sops.yaml, added by hand for now): $(ssh-to-age <"$pub")"

if [ "$new_key" = 1 ]; then
  echo "== 2. Commit the new key"
  branch="provision/$machine"
  git switch -c "$branch" 2>/dev/null || git switch "$branch"
  git add "$pub" "$backup"
  git commit -m "Add the decrypt key for $machine"
  if [ "$open_pr" = 1 ]; then
    git push -u origin "$branch"
    gh pr view "$branch" >/dev/null 2>&1 ||
      gh pr create --head "$branch" --title "Add the decrypt key for $machine" \
        --body "Made by provision. Contains the public key and its encrypted backup only."
  else
    echo "--no-pr: committed on $branch, nothing pushed"
  fi
else
  echo "== 2. Existing key: nothing to commit"
fi

echo "== 3. Old Tailscale device"
if [ "$new_key" = 1 ]; then
  echo "new machine: nothing to remove"
elif [ -z "${TAILSCALE_API_KEY:-}" ]; then
  echo "TAILSCALE_API_KEY not set: skipped; remove '$machine' in the admin console if it's listed"
else
  ids="$(curl -fsS -u "$TAILSCALE_API_KEY:" https://api.tailscale.com/api/v2/tailnet/-/devices |
    jq -r --arg m "$machine" '.devices[] | select(.hostname == $m) | .id')"
  for id in $ids; do
    curl -fsS -u "$TAILSCALE_API_KEY:" -X DELETE "https://api.tailscale.com/api/v2/device/$id" >/dev/null
    echo "removed device $id"
  done
  [ -n "$ids" ] || echo "none found"
fi

echo "== 4. Install .#$machine on $host"
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@$host" test -d /iso || {
  echo "$host isn't running the installer ISO; refusing to install (it would wipe the disk)" >&2
  exit 1
}
nixos-anywhere --flake ".#$machine" --extra-files "$work/extra" "root@$host"
echo "done: $machine should now boot as itself; its SSH host key is $name"
