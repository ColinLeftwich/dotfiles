# Two VMs, each with its own key and its own secrets file. Each must open its own
# file, and must not be able to open the other one's.
{
  inputs,
  pkgs,
}: let
  secrets = pkgs.runCommand "test-secrets" {nativeBuildInputs = [pkgs.age pkgs.sops];} ''
    mkdir $out
    for machine in first second; do
      age-keygen -pq -o $out/$machine.key
      echo "password: made-up-for-$machine" > plain.yaml
      sops encrypt --age "$(age-keygen -y $out/$machine.key)" plain.yaml > $out/$machine.yaml
    done
  '';

  vm = {
    config,
    lib,
    ...
  }: {
    imports = [
      inputs.sops-nix.nixosModules.sops
      ../modules/system/machine-secrets.nix
    ];
    system.extraDependencies = [secrets];
    sops.defaultSopsFile = lib.mkForce "${secrets}/${config.networking.hostName}.yaml";
    sops.secrets.password = {};
  };
in
  pkgs.testers.runNixOSTest {
    name = "machine-secrets";
    node.specialArgs = {inherit inputs;};
    nodes = {
      first = vm;
      second = vm;
    };
    testScript = ''
      def use_key(machine, key):
          machine.succeed(f"install -D -m 600 ${secrets}/{key}.key /var/lib/sops-nix/key.txt")

      start_all()
      for machine, name, other in [(first, "first", "second"), (second, "second", "first")]:
          machine.wait_for_unit("multi-user.target")

          use_key(machine, other)
          machine.fail("/run/current-system/activate")
          machine.fail("test -e /run/secrets/password")

          use_key(machine, name)
          machine.succeed("/run/current-system/activate")
          machine.succeed(f"test \"$(cat /run/secrets/password)\" = made-up-for-{name}")
          machine.fail("sudo -u nobody cat /run/secrets/password")
    '';
  }
