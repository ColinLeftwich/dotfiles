# Syncthing: the homelab is the always-on peer for documents and Obsidian
# notes, with file versioning so deletions can be undone (data-and-backups
# D1, D2). Devices reach it over Tailscale only: no global discovery or
# relays. Its identity (certificate and key) comes from sops, so a rebuilt VM
# is the same device to every peer. The web UI is at https://syncthing.<tailnet>.
{config, ...}: let
  folder = id: {
    path = "/var/lib/syncthing/${id}";
    # Peers are added here once their device IDs are known (build step 11).
    devices = [];
    # Old versions kept up to a year, thinned out over time.
    versioning = {
      type = "staggered";
      params = {
        cleanInterval = "3600";
        maxAge = "31536000";
      };
    };
  };
in {
  sops.secrets = {
    "syncthing/cert".owner = "syncthing";
    "syncthing/key".owner = "syncthing";
    "syncthing/gui-password".owner = "syncthing";
  };

  services.syncthing = {
    enable = true;
    dataDir = "/var/lib/syncthing";
    guiAddress = "127.0.0.1:8384";
    cert = config.sops.secrets."syncthing/cert".path;
    key = config.sops.secrets."syncthing/key".path;
    guiPasswordFile = config.sops.secrets."syncthing/gui-password".path;
    # Devices and folders come only from the repo.
    overrideDevices = true;
    overrideFolders = true;
    settings = {
      gui.user = "colin";
      options = {
        globalAnnounceEnabled = false;
        localAnnounceEnabled = false;
        relaysEnabled = false;
        natEnabled = false;
        urAccepted = -1;
      };
      devices = {};
      folders = {
        documents = folder "documents";
        obsidian = folder "obsidian";
      };
    };
  };

  # Sync traffic over the tailnet only.
  networking.firewall.interfaces.tailscale0 = {
    allowedTCPPorts = [22000];
    allowedUDPPorts = [22000];
  };

  # Backups (modules/nixos/backup.nix): the synced folders and their old
  # versions. No Postgres.
  services.restic.backups.data.paths = ["/var/lib/syncthing"];
  systemd.services = {
    restore-on-empty.before = ["syncthing.service" "syncthing-init.service"];
    syncthing.requires = ["restore-on-empty.service"];
    tailscale-serve = {
      after = ["tailscaled.service" "tailscaled-autoconnect.service"];
      wants = ["tailscaled.service"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        Restart = "on-failure";
        RestartSec = "30s";
      };
      path = [config.services.tailscale.package];
      script = "tailscale serve --bg --https=443 http://127.0.0.1:8384";
    };
  };
}
