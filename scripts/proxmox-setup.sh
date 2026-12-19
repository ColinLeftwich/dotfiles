#!/usr/bin/env bash
# Proxmox VE 9 host setup (decision "Proxmox host as code", runbook step 1c.5).
# Run as root on a fresh PVE 9.x (Debian 13 trixie) install. Safe to re-run.
#
#   ./proxmox-setup.sh [path-to-keys-file]   (default: https://github.com/ColinLeftwich.keys)
#
# Prints new API token secrets ONCE to stdout. Do not pipe this script into tee
# or a log file; copy the secrets into Bitwarden/sops right away.
#
# Sources:
#   Repos (deb822 formats): https://pve.proxmox.com/wiki/Package_Repositories
#   OpenTofu role/privileges: https://github.com/bpg/terraform-provider-proxmox/blob/main/docs/index.md
#   Tailscale apt repo:      https://pkgs.tailscale.com/stable/#debian-trixie
#   Subscription nag hook:   https://github.com/community-scripts/ProxmoxVE/blob/main/tools/pve/post-pve-install.sh
set -euo pipefail

KEYS_SRC="${1:-https://github.com/ColinLeftwich.keys}"
SRC_DIR=/etc/apt/sources.list.d

[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
command -v pveversion >/dev/null || { echo "Not a Proxmox VE host." >&2; exit 1; }

# --- 1. Package repos: disable enterprise, add no-subscription ---------------
# Disable (not delete) the enterprise repos by adding "Enabled: false".
for f in "$SRC_DIR/pve-enterprise.sources" "$SRC_DIR/ceph.sources"; do
  if [[ -f $f ]] && ! grep -q '^Enabled: false' "$f"; then
    sed -i "/^Types:/a Enabled: false" "$f"   # one per stanza
    echo "Disabled $f"
  fi
done
# No-subscription repo, exactly as on the wiki (file name proxmox.sources).
if [[ ! -f $SRC_DIR/proxmox.sources ]]; then
  cat >"$SRC_DIR/proxmox.sources" <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF
  echo "Added pve-no-subscription repo"
fi

# --- 2. Updates --------------------------------------------------------------
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get -y full-upgrade

# --- 3. Subscription nag: dpkg hook re-patches the UI after every upgrade -----
# The grep guard makes the patch idempotent; the hook re-applies it whenever
# proxmox-widget-toolkit is upgraded and overwrites the file.
cat >/usr/local/bin/pve-remove-nag.sh <<'EOF'
#!/bin/sh
WEB_JS=/usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js
if [ -s "$WEB_JS" ] && ! grep -q NoMoreNagging "$WEB_JS"; then
  sed -i -e "/data\.status/ s/!//" -e "/data\.status/ s/active/NoMoreNagging/" "$WEB_JS"
fi
EOF
chmod 755 /usr/local/bin/pve-remove-nag.sh
echo 'DPkg::Post-Invoke { "/usr/local/bin/pve-remove-nag.sh"; };' >/etc/apt/apt.conf.d/no-nag-script
/usr/local/bin/pve-remove-nag.sh

# --- 4. Root SSH keys (append only the ones missing) -------------------------
# On PVE, /root/.ssh/authorized_keys links to /etc/pve/priv/authorized_keys.
if [[ -f $KEYS_SRC ]]; then keys=$(cat "$KEYS_SRC"); else keys=$(curl -fsSL "$KEYS_SRC"); fi
AUTH=/root/.ssh/authorized_keys
touch "$AUTH"
while IFS= read -r key; do
  [[ $key =~ ^(ssh-|ecdsa-|sk-) ]] || continue
  grep -qxF "$key" "$AUTH" || { echo "$key" >>"$AUTH"; echo "Added SSH key: ${key:0:40}..."; }
done <<<"$keys"

# --- 5. Network bridge: the installer creates vmbr0; only check it -----------
grep -q '^iface vmbr0' /etc/network/interfaces \
  || echo "WARNING: no vmbr0 in /etc/network/interfaces; create the bridge in the UI."

# --- 6. Storage: let 'local' hold disk images that OpenTofu imports ----------
# bpg/proxmox download_file with content_type "import" needs the import type.
pvesm set local --content iso,vztmpl,backup,import

# The spinning disk becomes VM data storage later. Which disk is which is not
# verified, so this script never formats or partitions anything. Check lsblk,
# then run by hand (MANUAL, DESTROYS DATA ON THAT DISK, replace /dev/sdX):
#   pvesm add dir hdd --path /mnt/hdd --content images,import   # after mkfs + fstab
echo "--- Disks (nothing is changed here) ---"
lsblk -o NAME,SIZE,TYPE,ROTA,MODEL,MOUNTPOINTS

# --- 7. API users and tokens -------------------------------------------------
# Creates a token and prints its secret once (only when newly created).
new_token() { # user tokenname
  if ! pvesh get "/access/users/$1/token/$2" >/dev/null 2>&1; then
    echo "=== NEW TOKEN $1!$2: store the value in Bitwarden/sops now, it is not shown again ==="
    pveum user token add "$1" "$2" --privsep 0 --output-format json
    echo
  fi
}

# OpenTofu: privilege list copied from the bpg provider docs (their example).
# Trimmed from bpg's example (which its docs call "likely too permissive"):
# VM and storage rights only, no user, realm or permission management.
# Sys.Modify and Datastore.AllocateTemplate are what the image download needs.
TOFU_PRIVS="Datastore.AllocateSpace,Datastore.AllocateTemplate,Datastore.Audit,Sys.Audit,Sys.Modify,SDN.Use,VM.Allocate,VM.Audit,VM.Clone,VM.Config.CDROM,VM.Config.CPU,VM.Config.Cloudinit,VM.Config.Disk,VM.Config.HWType,VM.Config.Memory,VM.Config.Network,VM.Config.Options,VM.Console,VM.GuestAgent.Audit,VM.PowerMgmt,VM.Snapshot"
if pvesh get /access/roles/TofuProv >/dev/null 2>&1; then
  pveum role modify TofuProv --privs "$TOFU_PRIVS"   # keep in sync with this file
else
  pveum role add TofuProv --privs "$TOFU_PRIVS"
fi
pvesh get /access/users/tofu@pve >/dev/null 2>&1 || pveum user add tofu@pve --comment "OpenTofu"
pveum acl modify / --users tofu@pve --roles TofuProv
new_token tofu@pve tofu

# prometheus pve-exporter: read-only.
pvesh get /access/users/prometheus@pve >/dev/null 2>&1 \
  || pveum user add prometheus@pve --comment "pve-exporter (read-only)"
pveum acl modify / --users prometheus@pve --roles PVEAuditor
new_token prometheus@pve exporter

# --- 8. Tailscale from its official apt repo (no auth key here) --------------
if [[ ! -f $SRC_DIR/tailscale.list ]]; then
  curl -fsSL https://pkgs.tailscale.com/stable/debian/trixie.noarmor.gpg \
    -o /usr/share/keyrings/tailscale-archive-keyring.gpg
  curl -fsSL https://pkgs.tailscale.com/stable/debian/trixie.tailscale-keyring.list \
    -o "$SRC_DIR/tailscale.list"
  apt-get update
fi
dpkg -s tailscale >/dev/null 2>&1 || apt-get install -y tailscale

# --- 9. Checks ---------------------------------------------------------------
echo; echo "=== Checks ==="
pveversion
echo "--- Enabled apt sources ---"
for f in "$SRC_DIR"/*.sources "$SRC_DIR"/*.list; do
  if [[ -f $f ]] && ! grep -q '^Enabled: false' "$f"; then echo "$f"; fi
done
pveum user list
pvesm status
grep -E '^[a-z]+:|content' /etc/pve/storage.cfg
tailscale status || true
echo; echo "Next: run 'tailscale up' by hand to join the tailnet."
