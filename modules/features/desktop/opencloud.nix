{ self, inputs, ... }:
{

  flake.homeModules.opencloud =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      package = pkgs.opencloud-desktop;
      opencloud = lib.getExe' package "opencloud";
    in
    {
      home.packages = [ package ];

      programs.waybar.settings.main.tray.ignore-list = [
        "OpenCloud"
        "opencloud"
      ];

      gtk.gtk3.bookmarks = lib.mkBefore [ "file://${config.home.homeDirectory}/OpenCloud OpenCloud" ];

      systemd.user.services.opencloud = {
        Unit = {
          Description = "OpenCloud desktop sync client";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = opencloud;
          ExecStop = "${opencloud} --quit";
          KillMode = "process";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
