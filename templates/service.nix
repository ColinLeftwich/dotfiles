# Template for one homelab service: copy to services/<name>.nix and replace
# "example". One file per service; plain upstream NixOS options only, no custom
# options. The pattern is described in the docs repo (patterns.md).
{...}: {
  # 1. The service itself, from its upstream NixOS module.
  #    services.example.enable = true;

  # 2. Its own Postgres, inside this VM only (data-and-backups D9).
  services.postgresql = {
    enable = true;
    ensureDatabases = ["example"];
    ensureUsers = [
      {
        name = "example";
        ensureDBOwnership = true;
      }
    ];
  };

  # 3. Nightly dump in pg_dump's custom format (data-and-backups D12, D13).
  #    The pg_restore --list check, the restic run to Garage and the
  #    restore-on-empty job come with the backup pattern issue.
  services.postgresqlBackup = {
    enable = true;
    databases = ["example"];
    pgdumpOptions = "-Fc";
    compression = "none"; # -Fc output is already compressed
  };

  # 4. No firewall ports: the service is reached through Tailscale Serve
  #    (networking decisions), added with the Tailscale join issue.
}
