# Calibre-Web: the e-book library, synced to the Kobo e-reader
# (data-and-backups D6, D16). Reached at https://calibre-web.<tailnet> through
# Tailscale Serve. Calibre-Web keeps its settings in its own database
# (app.db); everything that matters is set from here at each start.
{
  config,
  pkgs,
  ...
}: let
  library = "/var/lib/calibre-library";
  appDb = "/var/lib/${config.services.calibre-web.dataDir}/app.db";
  calibreWeb = "${config.services.calibre-web.package}/bin/calibre-web -p ${appDb} -g /var/lib/${config.services.calibre-web.dataDir}/gdrive.db";
  # An empty Calibre library, made at build time: only metadata.db reaches
  # the VM, not Calibre itself.
  emptyLibrary = pkgs.runCommand "empty-calibre-library" {nativeBuildInputs = [pkgs.calibre];} ''
    export HOME=$TMPDIR
    calibredb --library-path=$TMPDIR/lib list >/dev/null
    mkdir $out
    cp $TMPDIR/lib/metadata.db $out/
  '';
in {
  sops.secrets."calibre-web/admin-password".owner = "calibre-web";

  services.calibre-web = {
    enable = true;
    listen.ip = "127.0.0.1";
    options = {
      calibreLibrary = library;
      enableBookUploading = true;
      # Kobo readers get kepub, converted by kepubify (no full Calibre).
      enableKepubify = true;
    };
  };

  systemd.tmpfiles.rules = ["d ${library} 0750 calibre-web calibre-web -"];

  # Before Calibre-Web: an empty library if there's none (after a restore
  # there is one), Kobo sync on, and the admin password from sops.
  systemd.services.calibre-web-setup = {
    before = ["calibre-web.service"];
    requiredBy = ["calibre-web.service"];
    after = ["restore-on-empty.service"];
    requires = ["restore-on-empty.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "calibre-web";
      Group = "calibre-web";
      StateDirectory = config.services.calibre-web.dataDir;
    };
    script = ''
      set -eu
      if [ ! -f ${library}/metadata.db ]; then
        install -m 640 ${emptyLibrary}/metadata.db ${library}/metadata.db
      fi
      __RUN_MIGRATIONS_AND_EXIT=1 ${calibreWeb}
      ${pkgs.sqlite}/bin/sqlite3 ${appDb} "update settings set config_kobo_sync = 1, config_kobo_proxy = 0"
      ${calibreWeb} -s "admin:$(cat ${config.sops.secrets."calibre-web/admin-password".path})"
    '';
  };

  # Backups (modules/nixos/backup.nix): the library and Calibre-Web's own
  # database (users, shelves, Kobo sync state). No Postgres.
  services.restic.backups.data.paths = [library "/var/lib/${config.services.calibre-web.dataDir}"];
  systemd.services.restore-on-empty.before = ["calibre-web.service" "calibre-web-setup.service"];

  systemd.services.tailscale-serve = {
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
    script = "tailscale serve --bg --https=443 http://127.0.0.1:${toString config.services.calibre-web.listen.port}";
  };
}
