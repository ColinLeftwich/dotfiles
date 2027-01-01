# The machine follows `main` on GitHub and updates itself, but only to commits
# signed with the Colin key.
{
  inputs,
  pkgs,
  ...
}: {
  imports = [inputs.comin.nixosModules.comin];

  services.comin = {
    enable = true;
    remotes = [
      {
        name = "origin";
        url = "https://github.com/ColinLeftwich/dotfiles.git";
      }
    ];
    sshAllowedSignersPath = "${pkgs.writeText "allowed-signers" ''
      colin namespaces="git" ${builtins.readFile ../../colin.keys}
    ''}";
  };
}
