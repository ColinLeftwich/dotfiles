# provision: install one machine from the flake onto a host booted from the
# generic installer ISO. Packaged by flake.nix (writeShellApplication adds
# the shebang, strict mode and the tools). Run from the repo root:
#
#   provision <machine> --host <address> [--no-pr]
#
# The machine's keys, each in keys/ as <name>.pub and an encrypted backup
# <name>.sops (sops, to the master and recovery decrypt keys in keys/):
#   <machine>-ssh-in   SSH host key, mldsa44-ed25519: made if missing
#   <machine>-decrypt  age key for sops-nix (post-quantum): made if missing
#   <machine>-ssh-out  colin's SSH key: restored if a backup exists, never made
#
# Steps, each safe to rerun:
#   1. Keys: reuse each key from its backup, or make it and back it up.
#   2. New keys only: commit them on a branch and open a PR for review
#      (--no-pr: commit locally, push nothing).
#   3. Rebuild only: remove the machine's old Tailscale device, if
#      TAILSCALE_API_KEY is set.
#   4. Install with nixos-anywhere, with the keys put in place. Refuses any
#      host that isn't running the installer, so an installed machine is never
#      wiped.
#
# Not done here yet: adding the decrypt key to .sops.yaml (waits for the
# secrets layout), and creating the VM and finding its address (--host is
# given by hand for now).
#
# Environment: SOPS_AGE_KEY_FILE, the master or recovery decrypt key, is
# needed only to reuse existing backups.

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

recipients="$(cat keys/master-decrypt.pub keys/recovery-decrypt.pub 2>/dev/null | paste -sd, -)" || true

# Secrets stay in RAM (tmpfs) and are removed on exit. extra/ mirrors the
# installed machine's root: nixos-anywhere copies it in as root.
work="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/provision.XXXXXX")"
trap 'rm -rf "$work"' EXIT
extra="$work/extra"
mkdir -p "$extra/etc/ssh" "$extra/var/lib/sops-nix"
chmod 755 "$extra" "$extra/etc" "$extra/etc/ssh" "$extra/var" "$extra/var/lib" "$extra/var/lib/sops-nix"
# Its own config with just the two recipients, so .sops.yaml's rules don't apply.
printf 'creation_rules:\n  - age: "%s"\n' "$recipients" >"$work/sops.yaml"

# An SSH-out key belongs to colin, so his ids must be pinned in the machine's
# config. Checked before any key is made.
chown_args=()
if [ -f "keys/$machine-ssh-out.sops" ]; then
  cfg=".#nixosConfigurations.$machine.config.users"
  uid="$(nix eval "$cfg.users.colin.uid")"
  gid="$(nix eval "$cfg.groups.$(nix eval --raw "$cfg.users.colin.group").gid")"
  [ "$uid" != null ] && [ "$gid" != null ] || {
    echo "keys/$machine-ssh-out.sops exists, but colin's uid or gid isn't pinned in .#$machine: pin it first" >&2
    exit 1
  }
  chown_args=(--chown /home/colin "$uid:$gid")
fi

restore() { # <name> <file>: decrypt keys/<name>.sops into <file>
  sops decrypt --input-type binary --output-type binary "keys/$1.sops" >"$2"
  chmod 600 "$2"
}
backup() { # <name> <file>: encrypt <file> into keys/<name>.sops
  [ -n "$recipients" ] || {
    echo "keys/master-decrypt.pub and keys/recovery-decrypt.pub are missing: make those keys first" >&2
    exit 1
  }
  mkdir -p keys
  sops --config "$work/sops.yaml" encrypt --input-type binary --output-type json "$2" >"keys/$1.sops"
}

echo "== 1. Keys"
name="$machine-ssh-in"
file="$extra/etc/ssh/ssh_host_mldsa44-ed25519_key"
rebuild=0
if [ -f "keys/$name.sops" ]; then
  echo "$name: reusing the backup"
  restore "$name" "$file"
  cp "keys/$name.pub" "$file.pub"
  rebuild=1
else
  ssh-keygen -q -t mldsa44-ed25519 -N "" -C "$name" -f "$file"
  mkdir -p keys
  cp "$file.pub" "keys/$name.pub"
  backup "$name" "$file"
  echo "$name: made a new key and backed it up"
fi

name="$machine-decrypt"
file="$extra/var/lib/sops-nix/key.txt"
if [ -f "keys/$name.sops" ]; then
  echo "$name: reusing the backup"
  restore "$name" "$file"
else
  age-keygen -o "$file" 2>/dev/null
  chmod 600 "$file"
  age-keygen -y "$file" >"keys/$name.pub"
  backup "$name" "$file"
  echo "$name: made a new key and backed it up"
fi
echo "$name public key (for .sops.yaml, added by hand for now): keys/$name.pub"

name="$machine-ssh-out"
if [ -f "keys/$name.sops" ]; then
  mkdir -p "$extra/home/colin/.ssh"
  chmod 755 "$extra/home" "$extra/home/colin"
  chmod 700 "$extra/home/colin/.ssh"
  file="$extra/home/colin/.ssh/id_mldsa44_ed25519"
  restore "$name" "$file"
  cp "keys/$name.pub" "$file.pub"
  echo "$name: reusing the backup"
else
  echo "$name: no backup, none placed"
fi

# Any of this machine's key files not yet committed, including ones made by an
# earlier run that stopped.
new_keys="$(git status --porcelain --untracked-files=all -- "keys/$machine-"*)"
if [ -n "$new_keys" ]; then
  echo "== 2. Commit the new keys"
  branch="provision/$machine"
  git switch -c "$branch" 2>/dev/null || git switch "$branch"
  git add -- "keys/$machine-"*
  git commit -m "Add keys for $machine"
  if [ "$open_pr" = 1 ]; then
    git push -u origin "$branch"
    gh pr view "$branch" >/dev/null 2>&1 ||
      gh pr create --head "$branch" --title "Add keys for $machine" \
        --body "Made by provision. Contains public keys and their encrypted backups only."
  else
    echo "--no-pr: committed on $branch, nothing pushed"
  fi
else
  echo "== 2. No new keys: nothing to commit"
fi

echo "== 3. Old Tailscale device"
if [ "$rebuild" = 0 ]; then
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
nixos-anywhere --flake ".#$machine" --extra-files "$extra" "${chown_args[@]}" "root@$host"
echo "done: $machine should now boot as itself, with SSH-in key $machine-ssh-in"
