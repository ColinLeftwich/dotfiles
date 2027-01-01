# The disc a new VM starts from, so it can be installed over SSH.
{modulesPath, ...}: {
  imports = [(modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")];

  nixpkgs.hostPlatform = "x86_64-linux";

  services.qemuGuest.enable = true;

  services.openssh.settings.PasswordAuthentication = false;
  users.users.root.openssh.authorizedKeys.keyFiles = [
    (builtins.path {path = ../../colin.keys;})
  ];
}
