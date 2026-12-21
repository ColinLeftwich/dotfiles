# Generic installer ISO for bare metal, used with nixos-anywhere.
# Carries only the Colin key (public), so it's safe to publish.
{modulesPath, ...}: {
  imports = [(modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")];

  users.users.root.openssh.authorizedKeys.keyFiles = [../../keys/colin.pub];
  services.openssh.settings.PasswordAuthentication = false;

  nix.settings.experimental-features = ["nix-command" "flakes"];
  nixpkgs.hostPlatform = "x86_64-linux";
}
