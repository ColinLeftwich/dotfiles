# Shared pieces for the machine tests.
#
# secrets: a sops file made at build time from plain values, encrypted to a
# throwaway age key. Both end up in the Nix store, so they're test-only.
# node: turns a real machine config into a test VM that boots with those
# secrets (the key is in place before sops-nix runs) and doesn't try to join
# Tailscale.
{pkgs}: let
  hex = n: s: builtins.substring 0 n (builtins.hashString "sha256" s);
in rec {
  # Garage's key format: GK + 24 hex digits, and a 64-digit hex secret.
  garageKey = client: {
    id = "GK${hex 24 "id-${client}"}";
    secret = hex 64 "secret-${client}";
  };
  garageClients = ["syncthing" "immich" "paperless" "calibre-web" "anki" "monitoring" "workstation"];
  garageSecrets = secrets "garage" {
    tailscale.auth-key = "test";
    garage = {
      rpc-secret = hex 64 "rpc";
      admin-token = "test-admin-token";
      metrics-token = "test-metrics-token";
      keys = pkgs.lib.genAttrs garageClients garageKey;
    };
  };
  # The Garage VM, reachable on the test network (standing in for the tailnet).
  garageNode = {
    imports = [../modules/nixos/vm-base.nix ../services/garage.nix (node garageSecrets)];
    networking.hostName = "garage";
    networking.firewall.allowedTCPPorts = [3900 3903];
    virtualisation.diskSize = 4096;
  };
  # A service VM's backup secrets for its own bucket.
  backupSecrets = client: {
    restic-password = "test-restic-${client}";
    garage-key-id = (garageKey client).id;
    garage-key-secret = (garageKey client).secret;
  };

  secrets = name: values:
    pkgs.runCommand "${name}-test-secrets" {
      nativeBuildInputs = [pkgs.age pkgs.sops];
      plain = builtins.toJSON values;
      passAsFile = ["plain"];
    } ''
      mkdir $out
      age-keygen -o $out/key.txt 2>/dev/null
      printf 'creation_rules:\n  - age: "%s"\n' "$(age-keygen -y $out/key.txt)" > config.yaml
      cp "$plainPath" plain.json
      sops --config config.yaml encrypt --input-type json --output-type yaml plain.json > $out/secrets.yaml
    '';

  node = fixture: {lib, ...}: {
    disko.enableConfig = false;
    boot.loader.grub.enable = lib.mkForce false;

    sops.defaultSopsFile = lib.mkForce "${fixture}/secrets.yaml";
    system.activationScripts.testAgeKey = lib.stringAfter ["specialfs"] ''
      install -D -m 600 ${fixture}/key.txt /var/lib/sops-nix/key.txt
    '';
    system.activationScripts.setupSecrets.deps = ["testAgeKey"];
    system.extraDependencies = [fixture];

    # No tailnet in a test: the auth key is decrypted but never used.
    services.tailscale.authKeyFile = lib.mkForce null;
    # comin has no network either; the comin-signed test covers it.
    services.comin.enable = lib.mkForce false;
  };
}
