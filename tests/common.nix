# Shared pieces for the machine tests.
#
# secrets: a sops file made at build time from plain values, encrypted to a
# throwaway age key. Both end up in the Nix store, so they're test-only.
# node: turns a real machine config into a test VM that boots with those
# secrets (the key is in place before sops-nix runs) and doesn't try to join
# Tailscale.
{pkgs}: {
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
