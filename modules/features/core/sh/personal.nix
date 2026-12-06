{ self, inputs, ... }:
{

  flake.homeModules.shPersonal =
    { pkgs, lib, ... }:
    {
      home.packages = with pkgs; [
        eza
        bat
        zoxide
        delta
        tlrc
        fd
      ];

      programs.fish = {
        enable = true;

        shellAliases = {
          ls = "${lib.getExe pkgs.eza} --color=auto --icons=auto --hyperlink=auto";
        };

        shellAbbrs = {
          ll = "ls -lhaF";
          tree = "ls -T";
          cp = "cp -v";
          mv = "mv -v";
          rm = "rm -v -i";
          ln = "ln -v";
          mkdir = "mkdir -v";
          rmdir = "rmdir -v";
          chmod = "chmod -v";
          chown = "chown -v";
        };

        functions = {
          fish_greeting = "";
          cdtmp = ''
            set ash (openssl rand -hex 4)
            mkdir /tmp/$ash
            cd /tmp/$ash
          '';
        };
      };

      programs.starship = {
        enable = true;
        enableFishIntegration = true;

        settings = {
          nix_shell = {
            format = "via [$symbol$state]($style) ";
            symbol = " ";
          };

          git_branch.disabled = false;
          git_commit.disabled = false;
          git_metrics.disabled = false;
          git_state.disabled = false;
          git_status.disabled = false;
        };
      };

      programs.fzf = {
        enable = true;
        enableFishIntegration = true;
        defaultCommand = "${lib.getExe pkgs.fd} --type f --hidden --exclude .git";
        fileWidget.command = "${lib.getExe pkgs.fd} --type f --hidden --exclude .git";
        fileWidget.options = [
          "--preview '${lib.getExe pkgs.bat} --color=always --style=numbers --line-range=:200 {}'"
        ];
        changeDirWidget.command = "${lib.getExe pkgs.fd} --type d --hidden --exclude .git";
        changeDirWidget.options = [
          "--preview '${lib.getExe pkgs.eza} --tree --level=2 --color=always --icons=always {}'"
        ];
      };

      programs.zoxide = {
        enable = true;
        enableFishIntegration = true;
        options = [ "--cmd cd" ];
      };

      programs.direnv = {
        enable = true;
        nix-direnv.enable = true;
        silent = true;
      };
      home.sessionVariables.DIRENV_LOG_FORMAT = "";

      programs.bat.extraPackages = with pkgs.bat-extras; [ batman ];
    };
}
