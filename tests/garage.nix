# The Garage VM: buckets and keys come up from the repo, a client backs up and
# restores with restic, and a key can't reach another client's bucket.
# Run: nix build .#checks.x86_64-linux.garage -L
{
  inputs,
  pkgs,
}: let
  common = import ./common.nix {inherit pkgs;};
  clients = ["syncthing" "immich" "paperless" "calibre-web" "anki" "monitoring" "workstation"];
  # Garage's key format: GK + 24 hex digits, and a 64-digit hex secret.
  hex = n: s: builtins.substring 0 n (builtins.hashString "sha256" s);
  key = c: {
    id = "GK${hex 24 "id-${c}"}";
    secret = hex 64 "secret-${c}";
  };
  fixture = common.secrets "garage" {
    tailscale.auth-key = "test";
    garage = {
      rpc-secret = hex 64 "rpc";
      admin-token = "test-admin-token";
      metrics-token = "test-metrics-token";
      keys = pkgs.lib.genAttrs clients key;
    };
  };
  immich = key "immich";
in
  pkgs.testers.runNixOSTest {
    name = "garage";
    node.specialArgs = {inherit inputs;};
    nodes = {
      garage = {
        # The machine file minus its platform (the test framework sets that).
        imports = [../modules/nixos/vm-base.nix ../services/garage.nix (common.node fixture)];
        networking.hostName = "garage";
        # The test network stands in for the tailnet.
        networking.firewall.allowedTCPPorts = [3900 3903];
        virtualisation.diskSize = 4096;
      };
      client = {pkgs, ...}: {
        environment.systemPackages = [pkgs.restic];
        environment.variables = {
          AWS_ACCESS_KEY_ID = immich.id;
          AWS_SECRET_ACCESS_KEY = immich.secret;
          RESTIC_PASSWORD = "test";
        };
      };
    };
    testScript = ''
      start_all()
      garage.wait_for_unit("garage-setup.service")
      garage.succeed("garage bucket list | grep -q immich")
      garage.succeed("garage key list | grep -q ${immich.id}")
      # Rerunning the setup changes nothing and doesn't fail.
      garage.succeed("systemctl restart garage-setup.service")

      # Metrics need the token.
      garage.succeed("curl -sf -H 'Authorization: Bearer test-metrics-token' http://localhost:3903/metrics | grep -q garage")
      garage.fail("curl -sf http://localhost:3903/metrics")

      client.wait_for_unit("multi-user.target")
      repo = "s3:http://garage:3900/immich"
      client.succeed(f"restic -r {repo} init")
      client.succeed("mkdir -p /data && echo hello-garage > /data/file")
      client.succeed(f"restic -r {repo} backup /data")
      client.succeed(f"restic -r {repo} restore latest --target /restore")
      client.succeed("test \"$(cat /restore/data/file)\" = hello-garage")

      # The immich key can't touch another client's bucket.
      client.fail("restic -r s3:http://garage:3900/paperless init")
    '';
  }
