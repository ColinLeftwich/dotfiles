# Paperless-ngx, and the backup piece every service uses: a new VM starts
# empty, its database and files back up to its Garage bucket, and a fresh VM
# restores them before Paperless starts. With Garage down, the fresh VM waits
# instead of starting empty. Run: nix build .#checks.x86_64-linux.paperless -L
{
  inputs,
  pkgs,
}: let
  common = import ./common.nix {inherit pkgs;};
  fixture = common.secrets "paperless" {
    tailscale.auth-key = "test";
    backup = common.backupSecrets "paperless";
    paperless.admin-password = "test-paperless-password";
  };
  service = {
    imports = [../modules/nixos/vm-base.nix ../modules/nixos/backup.nix ../services/paperless.nix (common.node fixture)];
    networking.hostName = "paperless";
    virtualisation.memorySize = 2048;
    virtualisation.diskSize = 4096;
  };
in
  pkgs.testers.runNixOSTest {
    name = "paperless";
    node.specialArgs = {inherit inputs;};
    nodes = {
      garage = common.garageNode;
      # The same machine twice: the first one, and its rebuild on an empty disk.
      first = service;
      rebuilt = service;
    };
    testScript = ''
      # Paperless only answers to its own name, as Tailscale Serve sends it.
      api = "curl -sf -u colin:test-paperless-password -H 'Host: paperless.tailnet-name.ts.net' http://127.0.0.1:28981/api"

      garage.start()
      garage.wait_for_unit("garage-setup.service")

      # A new service: no backup yet, so it starts empty.
      first.start()
      first.wait_for_unit("paperless-web.service", timeout=600)
      first.succeed("journalctl -u restore-on-empty | grep -q 'a new service, starting empty'")
      first.wait_until_succeeds(f"{api}/tags/", timeout=300)

      # Some data: a tag (in Postgres) and a file (under /var/lib/paperless).
      first.succeed(f"{api}/tags/ -X POST -H 'Content-Type: application/json' -d '{{\"name\": \"restore-me\"}}'")
      first.succeed("runuser -u paperless -- sh -c 'echo kept > /var/lib/paperless/restore-check'")

      # The nightly backup: dump, check, restic to Garage; a good run leaves its time.
      first.succeed("systemctl start restic-backups-data.service")
      first.succeed("grep -q homelab_backup_last_success_timestamp_seconds /var/lib/node-exporter-textfile/backup.prom")
      first.shutdown()

      # The rebuild with Garage down: it must wait, never start empty.
      garage.succeed("systemctl stop garage.service")
      rebuilt.start()
      rebuilt.wait_until_succeeds("journalctl -u restore-on-empty | grep -q \"Can't reach the backup repository\"", timeout=300)
      rebuilt.fail("journalctl -u restore-on-empty | grep -q 'starting empty'")
      rebuilt.fail("systemctl is-active paperless-web.service")

      # Garage back: the rebuild restores, then Paperless starts with the data.
      garage.succeed("systemctl start garage.service")
      rebuilt.wait_until_succeeds("journalctl -u restore-on-empty | grep -q 'Restoring the latest backup'", timeout=300)
      rebuilt.wait_for_unit("paperless-web.service", timeout=600)
      rebuilt.wait_until_succeeds(f"{api}/tags/ | grep -q restore-me", timeout=300)
      rebuilt.succeed("test \"$(cat /var/lib/paperless/restore-check)\" = kept")
      rebuilt.succeed("test -e /var/lib/restore-on-empty/done")
    '';
  }
