# Generic installer ISO for bare metal, used with nixos-anywhere.
# Carries only Colin's public SSH keys, so it's safe to publish.
{modulesPath, ...}: {
  imports = [(modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")];

  users.users.root.openssh.authorizedKeys.keyFiles = [../../colin.keys];
  services.openssh.settings.PasswordAuthentication = false;

  nix.settings.experimental-features = ["nix-command" "flakes"];
  nixpkgs.hostPlatform = "x86_64-linux";
}
