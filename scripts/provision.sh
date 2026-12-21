# provision: give one machine from the flake its keys, and install it.
# Packaged by flake.nix (writeShellApplication adds the shebang, strict mode
# and the tools). Run from the repo root:
#
#   provision <machine> --host <address> [--no-pr]   install a host booted from
#                                                    the generic installer ISO
#   provision <machine> --here [--no-pr]             on the machine itself, for
#                                                    one that isn't installed
#                                                    this way (desktop, laptop,
#                                                    Pi): keys only, no install
#
# The machine's keys, each in keys/ as <name>.pub and an encrypted backup
# <name>.sops (sops, to the master and recovery decrypt keys in keys/):
#   <machine>-ssh-in   SSH host key, mldsa44-ed25519
#                      at /etc/ssh/ssh_host_mldsa44_ed25519_key (root)
#   <machine>-decrypt  age key for sops-nix (post-quantum)
#                      at /var/lib/sops-nix/key.txt (root, 0600)
#   <machine>-ssh-out  colin's SSH key, mldsa44-ed25519
#                      at /home/colin/.ssh/id_mldsa44_ed25519 (colin)
# A key with a backup is restored from it; one without is made and backed up.
# The SSH-out key is made only with --here; installing restores it if its
# backup exists. Both modes write the same backups, so a machine set up with
# --here can later be reinstalled with --host and keeps its keys.
#
# Steps, each safe to rerun:
#   1. Keys: restore each key from its backup, or make it and back it up.
#   2. New keys only: commit them on a branch and open a PR for review
#      (--no-pr: commit locally, push nothing).
#   --host:
#   3. Rebuild only: remove the machine's old Tailscale device, if
#      TAILSCALE_API_KEY is set.
#   4. Install with nixos-anywhere, with the keys put in place. Refuses any
#      host that isn't running the installer, so an installed machine is never
#      wiped.
#   --here:
#   3. Put each key in place with sudo, replacing whatever is at its path, and
#      reload sshd if the host key changed. Refuses unless this machine's
#      hostname is <machine>'s. Old keys at other paths are left alone.
#
# Not done here yet: adding the decrypt key to .sops.yaml (waits for the
# secrets layout), and creating the VM and finding its address (--host is
# given by hand for now).
#
# Environment: SOPS_AGE_KEY_FILE, the master or recovery decrypt key, is
# needed only to restore existing backups.

usage() {
  echo "usage: provision <machine> (--host <address> | --here) [--no-pr]" >&2
  exit 2
}

machine=""
host=""
here=0
open_pr=1
while [ $# -gt 0 ]; do
  case "$1" in
    --host)
      host="${2:-}"
      shift 2
      ;;
    --here)
      here=1
      shift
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
[ -n "$machine" ] || usage
{ [ -n "$host" ] && [ "$here" = 0 ]; } || { [ -z "$host" ] && [ "$here" = 1 ]; } || usage
[ -f flake.nix ] || {
  echo "run from the repo root" >&2
  exit 1
}
hostname="$(nix eval --raw ".#nixosConfigurations.$machine.config.networking.hostName")" || {
  echo "no machine '$machine' in the flake" >&2
  exit 1
}
if [ "$here" = 1 ] && [ "$(cat /proc/sys/kernel/hostname)" != "$hostname" ]; then
  echo "this machine isn't $machine (its hostname isn't '$hostname'); refusing to put keys here" >&2
  exit 1
fi

# New keys are committed on this branch. An old one left from an earlier run
# would block that, so it's checked before any key is made.
branch="provision/$machine"
if git rev-parse --verify --quiet "refs/heads/$branch" >/dev/null &&
  [ "$(git branch --show-current)" != "$branch" ]; then
  echo "branch $branch already exists: merge or delete it, or switch to it, first" >&2
  exit 1
fi

recipients="$(cat keys/master-decrypt.pub keys/recovery-decrypt.pub 2>/dev/null | paste -sd, -)" || true

# Secrets stay in RAM (tmpfs) and are removed on exit. Keys are staged in
# extra/, which mirrors the machine's root: --host has nixos-anywhere copy it
# in as root; --here puts each file in place with sudo.
work="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/provision.XXXXXX")"
trap 'rm -rf "$work"' EXIT
extra="$work/extra"
mkdir -p "$extra/etc/ssh" "$extra/var/lib/sops-nix"
chmod 755 "$extra" "$extra/etc" "$extra/etc/ssh" "$extra/var" "$extra/var/lib" "$extra/var/lib/sops-nix"
# Its own config with just the two recipients, so .sops.yaml's rules don't apply.
printf 'creation_rules:\n  - age: "%s"\n' "$recipients" >"$work/sops.yaml"

# Installing restores an SSH-out key as colin's, by number, so his ids must be
# pinned in the machine's config. Checked before any key is made.
chown_args=()
if [ "$here" = 0 ] && [ -f "keys/$machine-ssh-out.sops" ]; then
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
ssh_key() { # <name> <file>: restore or make an SSH key and its .pub
  if [ -f "keys/$1.sops" ]; then
    restore "$1" "$2"
    cp "keys/$1.pub" "$2.pub"
    echo "$1: restored from its backup"
  else
    ssh-keygen -q -t mldsa44-ed25519 -N "" -C "$1" -f "$2"
    mkdir -p keys
    cp "$2.pub" "keys/$1.pub"
    backup "$1" "$2"
    echo "$1: made a new key and backed it up"
  fi
}

echo "== 1. Keys"
rebuild=0
[ -f "keys/$machine-ssh-in.sops" ] && rebuild=1
ssh_key "$machine-ssh-in" "$extra/etc/ssh/ssh_host_mldsa44_ed25519_key"

name="$machine-decrypt"
file="$extra/var/lib/sops-nix/key.txt"
if [ -f "keys/$name.sops" ]; then
  restore "$name" "$file"
  echo "$name: restored from its backup"
else
  age-keygen -o "$file" 2>/dev/null
  chmod 600 "$file"
  mkdir -p keys
  age-keygen -y "$file" >"keys/$name.pub"
  backup "$name" "$file"
  echo "$name: made a new key and backed it up"
fi
echo "$name public key (for .sops.yaml, added by hand for now): keys/$name.pub"

name="$machine-ssh-out"
if [ "$here" = 1 ] || [ -f "keys/$name.sops" ]; then
  mkdir -p "$extra/home/colin/.ssh"
  chmod 755 "$extra/home" "$extra/home/colin"
  chmod 700 "$extra/home/colin/.ssh"
  ssh_key "$name" "$extra/home/colin/.ssh/id_mldsa44_ed25519"
else
  echo "$name: no backup, none placed"
fi

# Any of this machine's key files not yet committed, including ones made by an
# earlier run that stopped.
new_keys="$(git status --porcelain --untracked-files=all -- "keys/$machine-"*)"
if [ -n "$new_keys" ]; then
  echo "== 2. Commit the new keys"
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

if [ "$here" = 1 ]; then
  echo "== 3. Put the keys in place on $machine"
  place() { # <path> <owner> <group> <mode>: install extra/<path> at /<path>
    if sudo cmp -s "$extra$1" "$1"; then
      echo "$1: already in place"
      return 1
    fi
    sudo install -D -o "$2" -g "$3" -m "$4" "$extra$1" "$1"
    echo "$1: put in place"
  }
  key=/etc/ssh/ssh_host_mldsa44_ed25519_key
  ssh_changed=0
  place "$key" root root 600 && ssh_changed=1
  place "$key.pub" root root 644 || true
  place /var/lib/sops-nix/key.txt root root 600 || true
  out=/home/colin/.ssh/id_mldsa44_ed25519
  place "$out" colin "$(id -gn colin)" 600 || true
  place "$out.pub" colin "$(id -gn colin)" 644 || true
  if [ "$ssh_changed" = 1 ]; then
    sudo systemctl try-reload-or-restart sshd.service
    echo "sshd reloaded: other machines see $machine's new host key ($machine-ssh-in)"
  fi
  echo "done: $machine has its keys"
  exit 0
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
