# Starts three VMs, each following a repo with one commit: signed with the right
# key, signed with another key, and not signed. Only the first may be accepted.
{
  inputs,
  pkgs,
}: let
  repos = pkgs.runCommand "test-repos" {nativeBuildInputs = [pkgs.git pkgs.openssh];} ''
    mkdir $out
    export HOME=$TMPDIR
    git config --global user.name test
    git config --global user.email test@example.invalid
    git config --global init.defaultBranch main
    git config --global gpg.format ssh

    ssh-keygen -q -t ecdsa -b 384 -N "" -f $out/right-key
    ssh-keygen -q -t ecdsa -b 384 -N "" -f $out/wrong-key
    echo "colin namespaces=\"git\" $(cat $out/right-key.pub)" > $out/allowed-signers

    make_repo() {
      git init -q $1
      echo '{ outputs = _: {}; }' > $1/flake.nix
      git -C $1 add flake.nix
      git -C $1 "''${@:2}"
      git clone -q --bare $1 $out/$1
    }
    make_repo signed -c user.signingkey=$out/right-key commit -q -S -m test
    make_repo wrong -c user.signingkey=$out/wrong-key commit -q -S -m test
    make_repo unsigned commit -q -m test
  '';

  vm = repo: {lib, ...}: {
    imports = [../modules/system/signed-updates.nix];
    nix.settings.experimental-features = ["nix-command" "flakes"];
    services.comin = {
      remotes = lib.mkForce [
        {
          name = "origin";
          url = "file://${repos}/${repo}";
        }
      ];
      sshAllowedSignersPath = lib.mkForce "${repos}/allowed-signers";
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "signed-updates";
    node.specialArgs = {inherit inputs;};
    nodes = {
      signed = vm "signed";
      wrong = vm "wrong";
      unsigned = vm "unsigned";
    };
    testScript = ''
      start_all()
      signed.wait_until_succeeds("comin status | grep -q 'signed by colin'", timeout=120)
      for machine in [wrong, unsigned]:
          machine.wait_until_succeeds("comin status | grep -q 'is not signed while it should be'", timeout=120)
          machine.succeed("journalctl -u comin | grep -q 'is not evaluated because it is not signed'")
    '';
  }
