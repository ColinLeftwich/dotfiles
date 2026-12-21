# Servers and VMs pull their config from main with comin and switch to it
# (deployment-and-ci D9). Only commits signed with the Colin key or the
# recovery Colin key are applied; a failed switch keeps the last good
# generation. A `testing-<hostname>` branch is tried with `switch-to-configuration
# test` (not kept across a reboot).
{
  inputs,
  lib,
  pkgs,
  ...
}: let
  # OpenSSH allowed-signers format: <principal> namespaces="git" <key>.
  signer = name: let
    key = lib.trim (builtins.readFile ../../keys/${name}.pub);
  in ''${name} namespaces="git" ${key}'';
  allowedSigners = pkgs.writeText "comin-allowed-signers" ''
    ${signer "colin"}
    ${signer "colin-recovery"}
  '';
in {
  imports = [inputs.comin.nixosModules.comin];

  services.comin = {
    enable = true;
    remotes = [
      {
        name = "origin";
        url = "https://github.com/ColinLeftwich/dotfiles.git";
      }
    ];
    sshAllowedSignersPath = "${allowedSigners}";
    # Each deployment reports to ntfy (deployment-and-ci D9): "deploys" topic,
    # and "alerts" too when it failed.
    postDeploymentCommand = pkgs.writeShellScript "comin-report" ''
      msg="$COMIN_HOSTNAME: $COMIN_STATUS at ''${COMIN_GIT_SHA:0:7} ($COMIN_GIT_MSG)"
      ${pkgs.curl}/bin/curl -fsS -d "$msg $COMIN_ERROR_MSG" http://monitoring:8080/deploys || true
      if [ "$COMIN_STATUS" = failed ]; then
        ${pkgs.curl}/bin/curl -fsS -H "Priority: high" -d "$msg $COMIN_ERROR_MSG" http://monitoring:8080/alerts || true
      fi
    '';
  };
}
