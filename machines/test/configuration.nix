{
  imports = [../../modules/profiles/vm.nix];

  networking.hostName = "test";

  system.stateVersion = "26.11";
}
