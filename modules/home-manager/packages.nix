{pkgs, ...}: let
  # nixpkgs' Discord 1.0.171 stages its modules in ~/.config/discord/<version>/modules,
  # but this Discord build looks in ~/.config/discord/module_data and crashes with
  # "Cannot find module 'discord_desktop_core'". Point it at the modules in the store
  # instead (they're already pinned there; updates are disabled anyway).
  # Drop this once nixpkgs fixes the package.
  discord = pkgs.discord.override {
    unwrappedDiscord = pkgs.discord.unwrappedDiscord.overrideAttrs (old: {
      postInstall =
        (old.postInstall or "")
        + ''
          info=$out/opt/Discord/resources/build_info.json
          ${pkgs.jq}/bin/jq --arg mods "$out/opt/Discord/modules" \
            '. + {disableUpdater: true, localModulesRoot: $mods}' "$info" > "$info.new"
          mv "$info.new" "$info"
        '';
    });
  };
in {
  home.packages = with pkgs; [
    neovim
    yazi
    curl
    tmux
    htop
    rsync
    libnotify
    fzf
    starship
    zoxide
    eza
    gnupg
    just
    nettools
    alejandra
    nerd-fonts.meslo-lg
    wireshark
    mpv
    signal-desktop
    kicad
    claude-code
    claude-desktop-fhs
    opencode
    opencode-desktop
    t3code
    noto-fonts
    noto-fonts-color-emoji
    noto-fonts-cjk-sans
    noto-fonts-cjk-serif
    popsicle
    whois
    pciutils
    nvtopPackages.nvidia
    code-cursor
    delta
    python314
    uv
    ffmpeg
    obsidian
    thunderbird
    ueberzugpp
    ripgrep
    typst
    discord # patched, see above
    github-cli
    bitwarden-cli
    fastfetch
    # protonvpn-gui
  ];
}
