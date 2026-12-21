# Secrets for servers and VMs: each machine opens only its own sops file,
# secrets/<machine>.yaml, with its decrypt key (put in place by provision).
{
  config,
  inputs,
  ...
}: {
  imports = [inputs.sops-nix.nixosModules.sops];

  sops.age.keyFile = "/var/lib/sops-nix/key.txt";
  sops.age.sshKeyPaths = [];
  sops.gnupg.sshKeyPaths = [];
  sops.defaultSopsFile = "${../../secrets}/${config.networking.hostName}.yaml";
  # The file is added on the core after the machine's keys exist, so it may
  # not be in the repo yet when the config first builds.
  sops.validateSopsFiles = false;
}
