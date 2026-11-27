{ self, inputs, ... }: {

  flake.homeModules.laptopHome =
    {
      config,
      pkgs,
      upkgs,
      ...
    }:
    {
      imports = [
        self.homeModules.gtk
        self.homeModules.darkmanSway
        self.homeModules.sway
        self.homeModules.sway_osd
        self.homeModules.kanshi
        self.homeModules.veila
        self.homeModules.swaync
        self.homeModules.waybar
        self.homeModules.vicinae

        self.homeModules.gammastep

        self.homeModules.gitPersonal
        self.homeModules.jujutsu
        self.homeModules.helixPersonal
        self.homeModules.vim
        self.homeModules.zed
        self.homeModules.wakatime
        self.homeModules.secrets
        self.homeModules.shPersonal
        self.homeModules.alacrittyPersonal
        self.homeModules.fontsPersonal
        self.homeModules.tools
        self.homeModules.xdg
        self.homeModules.ssh
        self.homeModules.firefox
        self.homeModules.thunderbird
        self.homeModules.tether
        self.homeModules.omdrop
        self.homeModules.opencloud
        self.homeModules.storageBox

        self.homeModules.options
        self.homeModules.identity
        self.homeModules.specialPackages
      ];

      config = {
        useHelixCache = false;
        useZedCache = true;

        identity = {
          name = "Kristen Couty";
          email = "kristen.couty@gmail.com";
        };

        home.username = "kristen";
        home.homeDirectory = "/home/kristen";
        home.stateVersion = "26.05";

        home.packages = with pkgs; [
          discord
          upkgs.spotifast
          bitwarden-desktop
          gimp-with-plugins
          onlyoffice-desktopeditors
          obs-studio
          localsend
          gnome-calculator

          vlc
          nautilus
          image-roll
          pavucontrol
          wdisplays
          networkmanagerapplet

          prismlauncher
          jdk25
          heroic
        ];

        systemd.user.startServices = "sd-switch";

        programs.home-manager.enable = true;
      };
    };
}
