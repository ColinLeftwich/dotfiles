{
  programs.git = {
    enable = true;
    settings.user = {
      name = "Colin Leftwich";
      email = "leftwichcolin@protonmail.com";
    };
    signing = {
      format = "ssh";
      key = "~/.ssh/colin.pub";
      signByDefault = true;
    };
  };
}
