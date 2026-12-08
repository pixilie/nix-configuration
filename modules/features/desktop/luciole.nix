{ self, inputs, ... }:
{

  flake.nixosModules.luciole =
    { pkgs, ... }:
    let
      luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      imports = [ inputs.luciole.nixosModules.default ];

      programs.luciole.enable = true;
      services.gvfs.enable = true;

      xdg.portal = {
        extraPortals = [ luciole ];
        config.sway."org.freedesktop.impl.portal.FileChooser" = [
          "luciole"
          "gtk"
        ];
      };
    };

  flake.homeModules.luciole =
    { lib, pkgs, ... }:
    let
      palettes = {
        dark = {
          primary = "#bec2ff";
          on_primary = "#1c247e";
          primary_container = "#5058b1";
          on_primary_container = "#d8d9ff";
          secondary = "#c1c3ed";
          on_secondary = "#2b2e4f";
          secondary_container = "#414467";
          on_secondary_container = "#b0b2db";
          tertiary = "#ffaaf4";
          on_tertiary = "#560f56";
          tertiary_container = "#8f448a";
          on_tertiary_container = "#ffcdf5";
          error = "#ffb4ab";
          on_error = "#690005";
          error_container = "#93000a";
          on_error_container = "#ffdad6";
          surface = "#131319";
          surface_container_low = "#1b1b21";
          surface_container = "#1f1f25";
          surface_container_high = "#292930";
          surface_container_highest = "#34343a";
          on_surface = "#e4e1e9";
          on_surface_variant = "#c6c5d3";
          outline_variant = "#464652";
          hover = "#ffaaf4";
          on_hover = "#560f56";
          shadow = "#000000";
          scrim = "#000000";
        };
        light = {
          primary = "#373f97";
          on_primary = "#ffffff";
          primary_container = "#5058b1";
          on_primary_container = "#d8d9ff";
          secondary = "#595c80";
          on_secondary = "#ffffff";
          secondary_container = "#d2d4fe";
          on_secondary_container = "#585a7f";
          tertiary = "#732b70";
          on_tertiary = "#ffffff";
          tertiary_container = "#8f448a";
          on_tertiary_container = "#ffcdf5";
          error = "#ba1a1a";
          on_error = "#ffffff";
          error_container = "#ffdad6";
          on_error_container = "#93000a";
          surface = "#fbf8ff";
          surface_container_low = "#f5f2fb";
          surface_container = "#efecf5";
          surface_container_high = "#eae7ef";
          surface_container_highest = "#e4e1e9";
          on_surface = "#1b1b21";
          on_surface_variant = "#464652";
          outline_variant = "#c6c5d3";
          hover = "#732b70";
          on_hover = "#ffffff";
          shadow = "#000000";
          scrim = "#000000";
        };
      };
    in
    {
      imports = [ inputs.luciole.homeModules.default ];

      programs.luciole.enable = true;

      xdg.configFile = lib.mapAttrs' (
        mode: colors:
        lib.nameValuePair "luciole/colors-${mode}.toml" {
          source = (pkgs.formats.toml { }).generate "luciole-colors-${mode}.toml" { inherit colors; };
        }
      ) palettes;
    };
}
