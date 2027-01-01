# The machine opens only its own file, secrets/<machine>.yaml, with its own key.
{config, ...}: {
  sops.defaultSopsFile = ../../secrets + "/${config.networking.hostName}.yaml";
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";
  sops.age.sshKeyPaths = [];
  sops.gnupg.sshKeyPaths = [];
}
