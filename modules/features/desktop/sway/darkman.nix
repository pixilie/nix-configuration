{ self, inputs, ... }: {

  flake.homeModules.darkmanSway =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      pkillExe = "${pkgs.procps}/bin/pkill";
      lnExe = "${pkgs.coreutils}/bin/ln";
      alacrittyColors = "${config.xdg.configHome}/alacritty";
      helixThemes = "${config.xdg.configHome}/helix/themes";
      mkdirExe = "${pkgs.coreutils}/bin/mkdir";
      echoExe = "${pkgs.coreutils}/bin/echo";
      swayncClientExe = "${config.services.swaync.package}/bin/swaync-client";
      swayncColors = "${config.xdg.configHome}/swaync";

      swayBorders = focused: unfocused: text: ''
        ${pkgs.sway}/bin/swaymsg 'client.focused ${focused} ${focused} ${text} ${focused} ${focused}; client.focused_inactive ${unfocused} ${unfocused} ${text} ${unfocused} ${unfocused}; client.unfocused ${unfocused} ${unfocused} ${text} ${unfocused} ${unfocused}'
      '';

      alacrittyTheme = mode: ''
        ${pkgs.coreutils}/bin/install -m 644 ${alacrittyColors}/colors-${mode}.toml ${alacrittyColors}/colors.toml.tmp
        ${pkgs.coreutils}/bin/mv -f ${alacrittyColors}/colors.toml.tmp ${alacrittyColors}/colors.toml
      '';

      lucioleColors = "${config.xdg.configHome}/luciole";

      lucioleTheme = mode: ''
        ${pkgs.coreutils}/bin/install -m 644 ${lucioleColors}/colors-${mode}.toml ${lucioleColors}/colors.toml.tmp
        ${pkgs.coreutils}/bin/mv -f ${lucioleColors}/colors.toml.tmp ${lucioleColors}/colors.toml
      '';

      qtTheme = mode: scheme: ''
        place() {
          ${pkgs.coreutils}/bin/install -m 644 "$1" "$2.tmp"
          ${pkgs.coreutils}/bin/mv -f "$2.tmp" "$2"
        }
        for qtct in qt5ct qt6ct; do
          place ${config.xdg.configHome}/$qtct/colors/${mode}.conf ${config.xdg.configHome}/$qtct/colors.conf
        done
        place ${config.xdg.dataHome}/color-schemes/${scheme}.colors ${config.xdg.configHome}/kdeglobals
        ${pkgs.systemd}/bin/busctl --user emit /kdeglobals org.kde.kconfig.notify ConfigChanged "a{saay}" 1 Colors:Header 0 || true
      '';
    in
    {
      home.activation.lucioleColors = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        mode=dark
        if [ "$(${lib.getExe config.services.darkman.package} get 2>/dev/null)" = light ]; then
          mode=light
        fi
        run ${pkgs.coreutils}/bin/install -m 644 ${lucioleColors}/colors-$mode.toml ${lucioleColors}/colors.toml.tmp
        run ${pkgs.coreutils}/bin/mv -f ${lucioleColors}/colors.toml.tmp ${lucioleColors}/colors.toml
      '';

      services.darkman = {
        enable = true;
        package = pkgs.darkman;

        settings = {
          usegeoclue = true;
        };

        darkModeScripts = {
          gtk-theme = ''
            ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/color-scheme "'prefer-dark'"
            ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/gtk-theme "'adw-gtk3-dark'"
          '';

          qt-theme = qtTheme "dark" "OneDark";

          wallpaper = ''
            ${pkgs.sway}/bin/swaymsg output "*" bg ${../../../../assets/media/wallpaper_dark.png} fill
          '';

          sway-borders = swayBorders "#61afef" "#000000" "#fffaf3";

          swaync = ''
            ${lnExe} -sf ${swayncColors}/colors-dark.css ${swayncColors}/colors.css
            ${swayncClientExe} --reload-css --skip-wait || true
          '';

          alacritty = alacrittyTheme "dark";

          luciole = lucioleTheme "dark";

          helix = ''
            ${mkdirExe} -p ${helixThemes}
            ${echoExe} 'inherits = "acid"' > ${helixThemes}/current.toml
            ${pkillExe} -USR1 -x hx || true
            ${pkillExe} -USR1 -x .hx-wrapped_ || true
          '';
        };

        lightModeScripts = {
          gtk-theme = ''
            ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/color-scheme "'prefer-light'"
            ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/gtk-theme "'adw-gtk3'"
          '';

          qt-theme = qtTheme "light" "OneLight";

          wallpaper = ''
            ${pkgs.sway}/bin/swaymsg output "*" bg ${../../../../assets/media/wallpaper_light.png} fill
          '';

          sway-borders = swayBorders "#1f4fbf" "#fafafa" "#383a42";

          swaync = ''
            ${lnExe} -sf ${swayncColors}/colors-light.css ${swayncColors}/colors.css
            ${swayncClientExe} --reload-css --skip-wait || true
          '';

          alacritty = alacrittyTheme "light";

          luciole = lucioleTheme "light";

          helix = ''
            ${mkdirExe} -p ${helixThemes}
            ${echoExe} 'inherits = "onelight"' > ${helixThemes}/current.toml
            ${pkillExe} -USR1 -x hx || true
            ${pkillExe} -USR1 -x .hx-wrapped_ || true
          '';
        };
      };
    };
}
