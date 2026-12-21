# Garage: the homelab's S3 storage (data-and-backups D14), one bucket per
# use. Every backup client has its own key, allowed into its own bucket only.
# Reached over Tailscale only: S3 on 3900, metrics on 3903.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # One bucket and one key per backup client. The key's ID and secret are in
  # this VM's sops file and in the client's own sops file.
  clients = ["syncthing" "immich" "paperless" "calibre-web" "anki" "monitoring" "workstation"];

  garage = "${config.services.garage.package}/bin/garage";
  secret = name: config.sops.secrets.${name}.path;
in {
  sops.secrets =
    {
      "garage/rpc-secret" = {};
      "garage/admin-token" = {};
      "garage/metrics-token" = {};
    }
    // lib.genAttrs (lib.concatMap (c: ["garage/keys/${c}/id" "garage/keys/${c}/secret"]) clients) (_: {});

  sops.templates."garage.env".content = ''
    GARAGE_RPC_SECRET=${config.sops.placeholder."garage/rpc-secret"}
    GARAGE_ADMIN_TOKEN=${config.sops.placeholder."garage/admin-token"}
    GARAGE_METRICS_TOKEN=${config.sops.placeholder."garage/metrics-token"}
  '';

  services.garage = {
    enable = true;
    package = pkgs.garage_2;
    environmentFile = config.sops.templates."garage.env".path;
    settings = {
      # One node: every object is stored once. Backups leave the homelab
      # through Backblaze B2 later (stage two).
      replication_factor = 1;
      db_engine = "sqlite";
      rpc_bind_addr = "[::]:3901";
      rpc_public_addr = "127.0.0.1:3901";
      s3_api = {
        s3_region = "garage";
        api_bind_addr = "[::]:3900";
      };
      admin.api_bind_addr = "[::]:3903";
    };
  };

  # Lays out the single node and creates every bucket and key, from the repo.
  # Safe to rerun: each step checks first.
  systemd.services.garage-setup = {
    description = "Garage layout, buckets and keys";
    after = ["garage.service"];
    requires = ["garage.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      EnvironmentFile = config.sops.templates."garage.env".path;
    };
    path = [pkgs.gawk pkgs.gnugrep];
    script = ''
      set -eu
      until ${garage} status >/dev/null 2>&1; do sleep 1; done

      node="$(${garage} node id -q | cut -d@ -f1)"
      if ! ${garage} layout show | grep -q "^Current cluster layout version: [1-9]"; then
        ${garage} layout assign -z homelab -c 1T "$node"
        ${garage} layout apply --version 1
      fi

      ${lib.concatMapStrings (c: ''
          ${garage} bucket info ${c} >/dev/null 2>&1 || ${garage} bucket create ${c}
          if ! ${garage} key info "$(cat ${secret "garage/keys/${c}/id"})" >/dev/null 2>&1; then
            ${garage} key import --yes -n ${c} "$(cat ${secret "garage/keys/${c}/id"})" "$(cat ${secret "garage/keys/${c}/secret"})"
          fi
          ${garage} bucket allow --read --write ${c} --key "$(cat ${secret "garage/keys/${c}/id"})"
        '')
        clients}
    '';
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [3900 3903];
}
