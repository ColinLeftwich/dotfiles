# Servers and VMs join the tailnet by themselves, tagged tag:server, with the
# OAuth client secret from their sops file (networking D2).
{config, ...}: {
  sops.secrets."tailscale/auth-key" = {};

  services.tailscale = {
    enable = true;
    openFirewall = true;
    authKeyFile = config.sops.secrets."tailscale/auth-key".path;
    authKeyParameters = {
      ephemeral = false;
      preauthorized = true;
    };
    extraUpFlags = ["--advertise-tags=tag:server"];
  };
}
