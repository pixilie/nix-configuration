{ self, inputs, ... }: {

  flake.nixosModules.sway = { pkgs, upkgs, ... }: {
    programs.sway = {
      enable = true;
      package = upkgs.swayfx;
      wrapperFeatures.gtk = true;
      extraPackages = with pkgs; [
        brightnessctl
        grim
        pulseaudio
        swayidle
        wmenu
      ];
    };

    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1";
      SSH_AUTH_SOCK = "/run/user/1000/gcr/ssh";
    };

    xdg.portal = {
      enable = true;
      wlr.enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

      config.sway = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "wlr" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "wlr" ];
      };
    };
  };

  flake.homeModules.sway =
    {
      pkgs,
      upkgs,
      config,
      lib,
      ...
    }:
    let
      modifier = "Mod4";
      terminal = "alacritty";
      up = "k";
      down = "j";
      left = "h";
      right = "l";

      focusedColor = "#61afef";
      resizeColor = "#d19a66";
      focusedClient = color: "client.focused ${color} ${color} #fffaf3 ${color} ${color}";
      enterResize = "mode resize; ${focusedClient resizeColor}; border pixel 3";
      exitResize = "mode default; ${focusedClient focusedColor}; border pixel 1";
    in
    {
      home.packages = with pkgs; [
        swaybg
        playerctl
        brightnessctl
        qt6.qtwayland
        notify-desktop
        grim
        slurp
        gradia
      ];

      services.autotiling.enable = true;

      wayland.windowManager.sway = {
        enable = true;
        package = upkgs.swayfx;
        checkConfig = false;
        xwayland = true;
        systemd.variables = lib.mkOptionDefault [ "GNOME_KEYRING_CONTROL" ];
        config = {
          inherit
            modifier
            terminal
            up
            down
            left
            right
            ;
          defaultWorkspace = "workspace 1";
          colors =
            let
              border = color: {
                border = color;
                background = color;
                text = "#fffaf3";
                indicator = color;
                childBorder = color;
              };
            in
            {
              focused = border focusedColor;
              focusedInactive = border "#000000";
              unfocused = border "#000000";
            };
          fonts = {
            names = [ "Noto Sans" ];
            size = 12.0;
          };

          window = {
            titlebar = false;
            border = 1;
            hideEdgeBorders = "smart";
            commands = [
              {
                criteria.all = true;
                command = "inhibit_idle fullscreen";
              }
              {
                criteria = {
                  app_id = "firefox";
                  title = "^Extension ?: \\(Bitwarden";
                };
                command = "floating enable, resize set 420 px 700 px, move position center";
              }
              {
                criteria.app_id = "be.alexandervanhee.gradia";
                command = "floating enable";
              }
              {
                criteria.app_id = "dev.noctalia.luciole-chooser";
                command = "floating enable, resize set 1100 px 700 px, move position center";
              }
            ];
          };

          keybindings = lib.mkOptionDefault {
            "${modifier}+Return" = "exec ${terminal}";
            "${modifier}+Shift+q" = "kill";
            "${modifier}+Shift+Return" = "exec firefox";
            "${modifier}+Shift+f" = "exec luciole";
            "${modifier}" = "exec swaymsg bar mode toggle";
            "${modifier}+Shift+s" = "exec systemctl suspend";
            "${modifier}+Shift+n" = "swaymsg exit";

            "${modifier}+${left}" = "focus left";
            "${modifier}+${right}" = "focus right";
            "${modifier}+${up}" = "focus up";
            "${modifier}+${down}" = "focus down";

            "${modifier}+1" = "workspace 1";
            "${modifier}+2" = "workspace 2";
            "${modifier}+3" = "workspace 3";
            "${modifier}+4" = "workspace 4";
            "${modifier}+5" = "workspace 5";
            "${modifier}+6" = "workspace 6";
            "${modifier}+7" = "workspace 7";
            "${modifier}+8" = "workspace 8";
            "${modifier}+9" = "workspace 9";
            "${modifier}+0" = "workspace 10";

            "${modifier}+Shift+1" = "move container to workspace 1";
            "${modifier}+Shift+2" = "move container to workspace 2";
            "${modifier}+Shift+3" = "move container to workspace 3";
            "${modifier}+Shift+4" = "move container to workspace 4";
            "${modifier}+Shift+5" = "move container to workspace 5";
            "${modifier}+Shift+6" = "move container to workspace 6";
            "${modifier}+Shift+7" = "move container to workspace 7";
            "${modifier}+Shift+8" = "move container to workspace 8";
            "${modifier}+Shift+9" = "move container to workspace 9";
            "${modifier}+Shift+0" = "move container to workspace 10";

            "${modifier}+r" = enterResize;

            "XF86AudioNext" = "exec swayosd-client --playerctl next";
            "XF86AudioPrev" = "exec swayosd-client --playerctl previous";
            "XF86AudioPlay" = "exec swayosd-client --playerctl play-pause";
            "XF86AudioRaiseVolume" = "exec swayosd-client --output-volume raise";
            "XF86AudioLowerVolume" = "exec swayosd-client --output-volume lower";
            "XF86AudioMute" = "exec swayosd-client --output-volume mute-toggle";
            "XF86MonBrightnessUp" = "exec swayosd-client --brightness raise";
            "XF86MonBrightnessDown" = "exec swayosd-client --brightness lower";
            "--release Caps_Lock" = "exec swayosd-client --caps-lock";

            "Print" = ''exec grim -g "$(slurp)" - | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}'';
            "Shift+Print" = ''exec grim -g "$(slurp)" - | gradia'';
          };

          modes.resize = {
            "${right}" = "resize shrink width 10 px";
            "${left}" = "resize grow width 10 px";
            "${up}" = "resize shrink height 10 px";
            "${down}" = "resize grow height 10 px";
            "Escape" = exitResize;
            "Return" = exitResize;
            "${modifier}+r" = exitResize;
          };

          input = {
            "type:touchpad" = {
              tap = "enabled";
              natural_scroll = "enabled";
              dwt = "disabled";
            };
            "type:keyboard" = {
              xkb_layout = "us,fr";
              xkb_options = "grp:ctrl_alt_toggle";
            };
          };
        };

        extraConfig = ''
          animation_duration_ms 150
          exec systemctl --user import-environment DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP SSH_AUTH_SOCK
          exec hash dbus-update-activation-environment 2>/dev/null && dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP SSH_AUTH_SOCK
          exec ${pkgs.gnome-keyring}/bin/gnome-keyring-daemon --start --components=secrets
        '';
      };

      services.swayidle = {
        enable = true;
        timeouts = [
          {
            timeout = 179;
            command = "${pkgs.playerctl}/bin/playerctl pause";
          }
          {
            timeout = 190;
            command = "${pkgs.sway}/bin/swaymsg 'output * dpms off'";
            resumeCommand = "${pkgs.sway}/bin/swaymsg 'output * dpms on'";
          }
          {
            timeout = 300;
            command = "${pkgs.systemd}/bin/systemctl suspend";
          }
        ];

        events = {
          after-resume = "${pkgs.sway}/bin/swaymsg 'output * dpms on'";
        };
      };

      services.poweralertd.enable = true;
    };
}
