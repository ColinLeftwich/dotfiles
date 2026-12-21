# One service's whole life on the backup piece: a new VM starts empty, gets
# some data, backs it up to Garage, and a rebuilt VM on an empty disk brings
# it back before the service starts. (The Garage-down case is in the
# paperless test.)
#
#   name:     the machine and its Garage bucket
#   service:  the service module
#   secrets:  the service's own sops values (backup and Tailscale are added)
#   unit:     the unit that must be up before the data checks
#   addData, checkData: Python, run on the first and the rebuilt VM (`m`)
{
  inputs,
  pkgs,
  name,
  service,
  secrets ? {},
  unit,
  addData,
  checkData,
  extraConfig ? {},
}: let
  common = import ./common.nix {inherit pkgs;};
  fixture = common.secrets name ({
      tailscale.auth-key = "test";
      backup = common.backupSecrets name;
    }
    // secrets);
  machine = {
    imports = [../modules/nixos/vm-base.nix ../modules/nixos/backup.nix service (common.node fixture) extraConfig];
    networking.hostName = name;
    virtualisation.memorySize = 2048;
    virtualisation.diskSize = 4096;
  };
in
  pkgs.testers.runNixOSTest {
    name = "restore-${name}";
    node.specialArgs = {inherit inputs;};
    nodes = {
      garage = common.garageNode;
      first = machine;
      rebuilt = machine;
    };
    testScript = ''
      garage.start()
      garage.wait_for_unit("garage-setup.service")

      m = first
      m.start()
      m.wait_for_unit("${unit}", timeout=900)
      m.succeed("journalctl -u restore-on-empty | grep -q 'a new service, starting empty'")
      ${addData}
      m.succeed("systemctl start restic-backups-data.service")
      m.succeed("grep -q homelab_backup_last_success_timestamp_seconds /var/lib/node-exporter-textfile/backup.prom")
      m.shutdown()

      m = rebuilt
      m.start()
      m.wait_until_succeeds("journalctl -u restore-on-empty | grep -q 'Restoring the latest backup'", timeout=300)
      m.wait_for_unit("${unit}", timeout=900)
      ${checkData}
    '';
  }
