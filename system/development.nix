{pkgs, ...}: {
  # Run generic-linux binaries that tools download at runtime
  # (e.g. `t3 up` fetches and executes a pinned prebuilt t3 runtime).
  programs.nix-ld.enable = true;

  users.users.colin.packages = with pkgs; [
    alejandra
    claude-code
    code-cursor
    delta
    github-cli
    just
    neovim
    python314
    uv
  ];
}
