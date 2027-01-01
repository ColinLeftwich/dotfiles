{
  imports = [../../modules/profiles/server.nix];

  networking.hostName = "test";

  system.stateVersion = "26.11";
}
