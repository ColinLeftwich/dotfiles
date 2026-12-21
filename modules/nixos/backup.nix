# Backups for a service VM (data-and-backups D9, D12, D13, D17; patterns.md,
# backup piece). Imported by every service machine. The service module itself
# sets what to back up, with upstream options only:
#
#   services.restic.backups.data.paths = [ "/var/lib/<service>" ];
#   services.postgresqlBackup.databases = [ "<service>" ];   (if it has one)
#   systemd.services.restore-on-empty.before = [ "<service>.service" ];
#
# What this adds:
# - Nightly: each database is dumped with pg_dump -Fc and the dump checked with
#   pg_restore --list; only then restic backs up the dumps and files to this
#   machine's own Garage bucket (named after the machine). A failed dump never
#   replaces a good backup.
# - A failure posts to ntfy; a good run leaves a timestamp that Prometheus
#   alerts on when it gets too old.
# - At boot, before the service starts, restore-on-empty brings back the
#   latest backup when this machine has never restored or started fresh.
#   A bucket with no snapshots means a new service: it starts empty.
{
  config,
  lib,
  pkgs,
  ...
}: let
  host = config.networking.hostName;
  backup = config.services.restic.backups.data;
  databases = config.services.postgresqlBackup.databases;
  dumpDir = config.services.postgresqlBackup.location;
  # Set once this machine has restored (or found nothing to restore).
  marker = "/var/lib/restore-on-empty/done";

  restic = "${pkgs.restic}/bin/restic";
  resticEnv = ''
    set -a
    . ${config.sops.templates."backup.env".path}
    set +a
    export RESTIC_REPOSITORY=${lib.escapeShellArg backup.repository}
    export RESTIC_PASSWORD_FILE=${backup.passwordFile}
  '';
  pg = config.services.postgresql.package;
in {
  sops.secrets = {
    "backup/restic-password" = {};
    "backup/garage-key-id" = {};
    "backup/garage-key-secret" = {};
  };
  sops.templates."backup.env".content = ''
    AWS_ACCESS_KEY_ID=${config.sops.placeholder."backup/garage-key-id"}
    AWS_SECRET_ACCESS_KEY=${config.sops.placeholder."backup/garage-key-secret"}
  '';

  services.postgresqlBackup = {
    # Dumps run as the first step of the backup instead of on their own timer.
    startAt = [];
    pgdumpOptions = "-Fc";
    compression = "none"; # -Fc output is already compressed
  };

  services.restic.backups.data = {
    repository = "s3:http://garage:3900/${host}";
    passwordFile = config.sops.secrets."backup/restic-password".path;
    environmentFile = config.sops.templates."backup.env".path;
    initialize = true;
    paths = lib.optional (databases != []) dumpDir;
    timerConfig = {
      OnCalendar = "02:00";
      RandomizedDelaySec = "30m";
      Persistent = true;
    };
    pruneOpts = ["--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6"];
    # Dump each database and check the dump before restic runs.
    backupPrepareCommand =
      lib.concatMapStrings (db: ''
        ${pkgs.systemd}/bin/systemctl start --wait postgresqlBackup-${db}.service
        ${pg}/bin/pg_restore --list ${dumpDir}/${db}.sql >/dev/null
      '')
      databases;
  };

  systemd.services.restic-backups-data = {
    onFailure = ["notify-failure@%n.service"];
    # A good run leaves its time for Prometheus (alert: BackupTooOld).
    serviceConfig.ExecStartPost = [
      "${pkgs.writeShellScript "backup-timestamp" ''
        echo "homelab_backup_last_success_timestamp_seconds $(date +%s)" > /var/lib/node-exporter-textfile/backup.prom.tmp
        mv /var/lib/node-exporter-textfile/backup.prom.tmp /var/lib/node-exporter-textfile/backup.prom
      ''}"
    ];
  };

  systemd.services.restore-on-empty = {
    description = "Restore this service's data from its latest backup, if it has none yet";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "postgresql.service" "postgresql-setup.service"];
    wants = ["network-online.target"];
    unitConfig.ConditionPathExists = "!${marker}";
    onFailure = ["notify-failure@%n.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # It waits for Garage as long as it takes (the service waits with it).
      TimeoutStartSec = "infinity";
    };
    path = [pkgs.coreutils pkgs.util-linux pkgs.curl] ++ lib.optional (databases != []) pg;
    script = ''
      set -eu
      ${resticEnv}
      export RESTIC_CACHE_DIR=/var/cache/restore-on-empty
      # New and empty (no repository, or no snapshot in it) starts fresh.
      # Anything else (Garage down, a bad key) waits and tries again: it must
      # never be taken for "new". One ntfy message after about 5 minutes.
      tries=0
      while :; do
        rc=0
        if ! curl -s -o /dev/null --max-time 10 http://garage:3900; then
          rc=unreachable
          err="Garage doesn't answer"
        else
          err="$(timeout 300 ${restic} cat config 2>&1 >/dev/null)" || rc=$?
        fi
        if [ "$rc" = 0 ] || [ "$rc" = 10 ]; then
          break
        fi
        echo "Can't reach the backup repository ($rc: $err); trying again in 30 s." >&2
        tries=$((tries + 1))
        if [ "$tries" = 10 ]; then
          curl -fsS -H "Title: ${host}: waiting to restore" -H "Priority: high" \
            -d "restore-on-empty can't reach its backup: $err" http://monitoring:8080/alerts || true
        fi
        sleep 30
      done

      if [ "$rc" = 10 ]; then
        echo "No backup repository yet: a new service, starting empty."
      elif [ -z "$(${restic} snapshots --json --latest 1 | tr -d '[]\n ' | sed 's/^null$//')" ]; then
        echo "No snapshot yet: a new service, starting empty."
      else
        echo "Restoring the latest backup."
        ${restic} restore latest --target /
        ${lib.concatMapStrings (db: ''
          # As the superuser (extensions need it); the dump keeps its owners.
          runuser -u postgres -- pg_restore --clean --if-exists -d ${db} ${dumpDir}/${db}.sql
        '')
        databases}
      fi
      mkdir -p "$(dirname ${marker})"
      touch ${marker}
    '';
  };
}
