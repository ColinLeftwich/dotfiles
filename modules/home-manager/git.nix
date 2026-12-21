{
  programs.git = {
    enable = true;
    settings.user = {
      name = "Colin Leftwich";
      email = "leftwichcolin@protonmail.com";
    };
    # Every commit signed with the Colin key (SSH, not GPG).
    signing = {
      format = "ssh";
      key = "~/.ssh/colin.pub";
      signByDefault = true;
    };
  };
}
