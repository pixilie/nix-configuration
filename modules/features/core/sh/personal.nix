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
          format = lib.replaceStrings [ "\n" ] [ "" ] ''
            $username$hostname$localip$shlvl$singularity$kubernetes$nats$directory$vcsh
            $vcs
            $docker_context$package$bun$c$cmake$cobol$cpp$daml$dart$deno$dotnet$elixir$elm
            $erlang$fennel$fortran$gleam$golang$gradle$haskell$haxe$helm$java$julia$kotlin
            $lua$maven$mojo$nim$nodejs$ocaml$odin$opa$perl$php$pulumi$purescript$python
            $quarto$raku$rlang$red$ruby$rust$scala$solidity$swift$terraform$typst$vlang
            $vagrant$xmake$zig$buf$guix_shell$nix_shell$conda$pixi$meson$spack
            $memory_usage$aws$gcloud$openstack$azure$direnv$env_var$mise$crystal$custom
            $sudo$cmd_duration$line_break$jobs$battery$time$status$container$netns$os
            $shell$character
          '';

          vcs.order = [
            "jj"
            "git"
          ];

          nix_shell = {
            format = "via [$symbol$state]($style) ";
            symbol = " ";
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
