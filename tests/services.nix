# The restore test (tests/restore.nix) for each service except Paperless,
# which has its own. Run one: nix build .#checks.x86_64-linux.restore-anki -L
{
  inputs,
  pkgs,
}: let
  restore = args: import ./restore.nix ({inherit inputs pkgs;} // args);
  lib = pkgs.lib;
in {
  restore-anki = restore {
    name = "anki";
    service = ../services/anki.nix;
    secrets.anki.colin-password = "test-anki-password";
    unit = "anki-sync-server.service";
    addData = ''
      m.wait_until_succeeds("curl -s 127.0.0.1:27701/ -o /dev/null")
      m.succeed("mkdir -p /var/lib/private/anki-sync-server/colin && echo kept > /var/lib/private/anki-sync-server/colin/restore-check")
    '';
    checkData = ''
      m.wait_until_succeeds("curl -s 127.0.0.1:27701/ -o /dev/null")
      m.succeed("test \"$(cat /var/lib/private/anki-sync-server/colin/restore-check)\" = kept")
    '';
  };

  restore-calibre-web = restore {
    name = "calibre-web";
    service = ../services/calibre-web.nix;
    # Calibre-Web's rules: upper and lower case, a digit and a symbol.
    secrets.calibre-web.admin-password = "Test-Calibre-Passw0rd!";
    unit = "calibre-web.service";
    addData = ''
      m.wait_until_succeeds("curl -sf 127.0.0.1:8083/login -o /dev/null", timeout=300)
      # Kobo sync is on, and the library exists.
      m.succeed("sqlite3 /var/lib/calibre-web/app.db 'select config_kobo_sync from settings' | grep -qx 1")
      m.succeed("test -f /var/lib/calibre-library/metadata.db")
      m.succeed("runuser -u calibre-web -- sh -c 'echo kept > /var/lib/calibre-library/restore-check'")
    '';
    checkData = ''
      m.wait_until_succeeds("curl -sf 127.0.0.1:8083/login -o /dev/null", timeout=300)
      m.succeed("test \"$(cat /var/lib/calibre-library/restore-check)\" = kept")
      m.succeed("sqlite3 /var/lib/calibre-web/app.db 'select config_kobo_sync from settings' | grep -qx 1")
    '';
    extraConfig = {pkgs, ...}: {environment.systemPackages = [pkgs.sqlite];};
  };

  restore-syncthing = let
    # A throwaway device identity; the real one comes from sops.
    identity = pkgs.runCommand "syncthing-test-identity" {nativeBuildInputs = [pkgs.syncthing];} ''
      syncthing generate --home $out >/dev/null
    '';
  in
    restore {
      name = "syncthing";
      service = ../services/syncthing.nix;
      secrets.syncthing = {
        cert = "unused";
        key = "unused";
        gui-password = "test-syncthing-password";
      };
      unit = "syncthing.service";
      extraConfig = {
        services.syncthing.cert = lib.mkForce "${identity}/cert.pem";
        services.syncthing.key = lib.mkForce "${identity}/key.pem";
      };
      addData = ''
        def device_id(m):
            m.wait_until_succeeds("grep -q '<apikey>' /var/lib/syncthing/.config/syncthing/config.xml", timeout=300)
            key = m.succeed("grep -o '<apikey>[^<]*' /var/lib/syncthing/.config/syncthing/config.xml | cut -d'>' -f2").strip()
            out = m.wait_until_succeeds(f"curl -sf -H 'X-API-Key: {key}' 127.0.0.1:8384/rest/system/status", timeout=300)
            return __import__("json").loads(out)["myID"]
        first_id = device_id(m)
        m.wait_for_unit("syncthing-init.service")
        m.wait_until_succeeds("test -d /var/lib/syncthing/documents", timeout=120)
        m.succeed("runuser -u syncthing -- sh -c 'echo kept > /var/lib/syncthing/documents/restore-check'")
      '';
      checkData = ''
        m.succeed("test \"$(cat /var/lib/syncthing/documents/restore-check)\" = kept")
        # The same device to every peer after a rebuild.
        assert device_id(m) == first_id, "device ID changed"
      '';
    };

  restore-immich = restore {
    name = "immich";
    service = ../services/immich.nix;
    unit = "immich-server.service";
    extraConfig = {lib, ...}: {
      # Face search is heavy and not what this test is about.
      services.immich.machine-learning.enable = lib.mkForce false;
      virtualisation.memorySize = lib.mkForce 4096;
    };
    addData = ''
      import json
      api = "http://127.0.0.1:2283/api"
      m.wait_until_succeeds(f"curl -sf {api}/server/ping", timeout=900)
      m.succeed(f"curl -sf -X POST -H 'Content-Type: application/json' -d '{{\"email\":\"colin@test.invalid\",\"password\":\"test\",\"name\":\"colin\"}}' {api}/auth/admin-sign-up")
      def token(m):
          out = m.succeed(f"curl -sf -X POST -H 'Content-Type: application/json' -d '{{\"email\":\"colin@test.invalid\",\"password\":\"test\"}}' {api}/auth/login")
          return json.loads(out)["accessToken"]
      t = token(m)
      m.succeed(f"curl -sf -X POST -H 'Authorization: Bearer {t}' -H 'Content-Type: application/json' -d '{{\"albumName\":\"restore-me\"}}' {api}/albums")
      m.succeed("runuser -u immich -- sh -c 'echo kept > /var/lib/immich/restore-check'")
    '';
    checkData = ''
      m.wait_until_succeeds(f"curl -sf {api}/server/ping", timeout=900)
      t = token(m)
      m.succeed(f"curl -sf -H 'Authorization: Bearer {t}' {api}/albums | grep -q restore-me")
      m.succeed("test \"$(cat /var/lib/immich/restore-check)\" = kept")
    '';
  };
}
