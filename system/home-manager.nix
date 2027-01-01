{inputs, ...}: {
  imports = [inputs.home-manager.nixosModules.default];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.colin.imports = [
      ../home/common.nix
      ../home/packages.nix
      ../home/shells.nix
      ../home/alacritty.nix
      ../home/zeditor.nix
      ../home/git.nix
    ];
  };
}
