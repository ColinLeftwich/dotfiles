{
  pkgs,
  inputs,
  ...
}: {
  nix.settings.experimental-features = ["nix-command" "flakes"];

  nix.gc = {
    automatic = true;
    dates = "daily";
    options = "--delete-older-than 7d";
  };

  sops.defaultSopsFile = ../../secrets/secrets.yaml;
  sops.defaultSopsFormat = "yaml";
  sops.age.keyFile = "/home/colin/.config/sops/age/keys.txt";

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.PermitRootLogin = "no";
    # One host key, hybrid post-quantum, put in place by provision --here; no
    # RSA or ed25519 host keys.
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
    ];
  };

  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  networking.networkmanager.enable = true;
  programs.zsh.enable = true;

  # Run generic-linux binaries that tools download at runtime
  # (e.g. `t3 up` fetches and executes a pinned prebuilt t3 runtime).
  programs.nix-ld.enable = true;

  users.users.colin = {
    isNormalUser = true;
    # Pinned so provision can restore colin's SSH-out key with the right owner.
    uid = 1000;
    description = "Colin Leftwich";
    extraGroups = ["networkmanager" "wheel"];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keyFiles = [
      (builtins.path {path = ../../keys/colin.pub;})
    ];
  };

  nixpkgs.config = {
    allowUnfree = true;
    permittedInsecurePackages = [
      "electron-40.10.5" # required by vesktop until nixpkgs updates its electron
    ];
  };

  nixpkgs.overlays = [inputs.claude-desktop.overlays.default];

  environment.systemPackages = with pkgs; [
    git
    vim
    sops
  ];

  # SSH agent: plain OpenSSH's. GPG isn't used for signing or SSH any more
  # (commits are signed with the Colin key over SSH).
  programs.ssh.startAgent = true;

  system.stateVersion = "25.05";
}
