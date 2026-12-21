# comin applies only commits signed by an allowed SSH key, with a P-384 key
# like the Colin key (comin's own tests only use ed25519).
# Run: nix build .#checks.x86_64-linux.comin-signed -L
#
# The keys are made at build time and are throwaway: they end up in the Nix
# store, so they must never be used for anything else.
{
  inputs,
  pkgs,
}: let
  fixture = pkgs.runCommand "comin-signed-fixture" {nativeBuildInputs = [pkgs.git pkgs.openssh];} ''
    mkdir $out
    export HOME=$TMPDIR
    git config --global user.name test
    git config --global user.email test@example.invalid
    git config --global init.defaultBranch main
    for k in allowed other; do
      ssh-keygen -q -t ecdsa -b 384 -N "" -C $k -f $out/$k
    done
    printf 'test namespaces="git" %s\n' "$(cat $out/allowed.pub)" > $out/allowed-signers

    # One repo per case: signed by the allowed key, by another key, unsigned.
    repo() { # <name> [<key>]
      git init -q work-$1
      echo '{ outputs = _: {}; }' > work-$1/flake.nix
      git -C work-$1 add flake.nix
      if [ -n "''${2:-}" ]; then
        git -C work-$1 -c gpg.format=ssh -c user.signingkey=$out/$2 commit -q -S -m init
      else
        git -C work-$1 commit -q -m init
      fi
      git clone -q --bare work-$1 $out/$1.git
    }
    repo signed allowed
    repo wrong other
    repo unsigned
    git -C $out/signed.git cat-file -p main | grep -q 'BEGIN SSH SIGNATURE'
  '';

  common = import ./common.nix {inherit pkgs;};
  secrets = common.secrets "comin-signed" {tailscale.auth-key = "test";};

  node = repo: {lib, ...}: {
    imports = [../modules/nixos/vm-base.nix (common.node secrets)];
    services.comin = {
      # The test helper switches comin off; this test is about comin.
      enable = lib.mkOverride 40 true;
      remotes = lib.mkForce [
        {
          name = "origin";
          url = "file://${fixture}/${repo}.git";
        }
      ];
      sshAllowedSignersPath = lib.mkForce "${fixture}/allowed-signers";
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "comin-signed";
    node.specialArgs = {inherit inputs;};
    nodes = {
      signed = node "signed";
      wrong = node "wrong";
      unsigned = node "unsigned";
    };
    testScript = ''
      start_all()
      for m in [signed, wrong, unsigned]:
          m.wait_for_unit("comin.service")

      # Signed by the allowed P-384 key: accepted.
      signed.wait_until_succeeds("comin status | grep -q 'signed by test'", timeout=120)

      # Signed by a key that isn't allowed, or not signed: refused.
      for m in [wrong, unsigned]:
          m.wait_until_succeeds("comin status | grep -q 'is not signed while it should be'", timeout=120)
          m.succeed("journalctl -u comin | grep -q 'is not evaluated because it is not signed'")
    '';
  }
