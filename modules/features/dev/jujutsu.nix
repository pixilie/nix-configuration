{ self, inputs, ... }:
{

  flake.homeModules.jujutsu =
    { config, ... }:
    let
      inherit (config.identity) name email signingKey;
      allowedSigners = "${config.home.homeDirectory}/.ssh/allowed_signers";
    in
    {
      programs.jujutsu = {
        enable = true;

        settings = {
          user = {
            inherit name email;
          };

          signing = {
            behavior = "drop";
            backend = "ssh";
            key = signingKey;
            backends.ssh.allowed-signers = allowedSigners;
          };

          ui.default-command = "log";

          revsets.git-sign-on-push = "~signed() & mine()";

          aliases = {
            ui = [
              "util"
              "exec"
              "--"
              "jjui"
            ];
            tug = [
              "bookmark"
              "move"
              "--from"
              "heads(::@- & bookmarks())"
              "--to"
              "@-"
            ];
          };
        };
      };

      programs.difftastic.jujutsu.enable = true;

      programs.jjui.enable = true;
    };
}
