# sops-nix opens a secret with a post-quantum age key, on the VM base.
# Run: nix build .#checks.x86_64-linux.sops-pq -L
#
# The keys are made at build time and are throwaway: they end up in the Nix
# store, so they must never be used for anything else.
{
  inputs,
  pkgs,
}: let
  fixture = pkgs.runCommand "sops-pq-fixture" {nativeBuildInputs = [pkgs.age pkgs.sops];} ''
    mkdir $out
    for k in machine master other; do
      age-keygen -o $out/$k.txt 2>/dev/null
    done
    # age-keygen makes post-quantum keys by default; make sure of it.
    age-keygen -y $out/machine.txt | grep -q '^age1pq1'

    rules() { printf 'creation_rules:\n  - age: "%s"\n' "$1" > config.yaml; }
    echo 'test-secret: hello-post-quantum' > plain.yaml
    rules "$(age-keygen -y $out/machine.txt),$(age-keygen -y $out/master.txt)"
    sops --config config.yaml encrypt plain.yaml > $out/secrets.yaml
    test "$(grep -c 'recipient: age1pq1' $out/secrets.yaml)" = 2
  '';

  node = {lib, ...}: {
    imports = [
      ../modules/nixos/vm-base.nix
      inputs.sops-nix.nixosModules.sops
    ];
    disko.enableConfig = false;
    boot.loader.grub.enable = lib.mkForce false;

    # The real path, as provision puts it. The VM boots without it; the test
    # puts a key there and reruns activation, where sops-nix opens secrets.
    sops.age.keyFile = "/var/lib/sops-nix/key.txt";
    system.extraDependencies = [fixture];
    sops.age.sshKeyPaths = [];
    sops.gnupg.sshKeyPaths = [];
    # The secrets file is built by the test, so it doesn't exist at eval time.
    sops.validateSopsFiles = false;
    sops.defaultSopsFile = "${fixture}/secrets.yaml";
    sops.secrets.test-secret = {
      owner = "colin";
      mode = "0400";
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "sops-pq";
    node.specialArgs = {inherit inputs;};
    nodes = {
      vm = node;
      wrong = node;
    };
    testScript = ''
      start_all()

      # The machine's decrypt key: the secret opens.
      vm.wait_for_unit("multi-user.target")
      vm.fail("test -e /run/secrets/test-secret")
      vm.succeed("install -D -m 600 ${fixture}/machine.txt /var/lib/sops-nix/key.txt")
      vm.succeed("/run/current-system/activate")
      vm.succeed("test \"$(cat /run/secrets/test-secret)\" = hello-post-quantum")
      vm.succeed("test \"$(stat -c '%U %a' /run/secrets/test-secret)\" = 'colin 400'")

      # A key the secret wasn't encrypted to: it must not open.
      wrong.wait_for_unit("multi-user.target")
      wrong.succeed("install -D -m 600 ${fixture}/other.txt /var/lib/sops-nix/key.txt")
      wrong.fail("/run/current-system/activate")
      wrong.fail("test -e /run/secrets/test-secret")
    '';
  }
