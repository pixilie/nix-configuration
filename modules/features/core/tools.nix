{ self, inputs, ... }:
{

  flake.homeModules.tools =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        # Utilities
        wl-clipboard
        dconf
        openssl
        pkg-config
        xdg-utils
        unzip
        wl-mirror

        # Dev tools
        man-pages
        direnv
        gnumake
        just
        bintools-unwrapped
        inputs.claude-code.packages.${pkgs.stdenv.hostPlatform.system}.claude-code

        # Networking tools
        arp-scan-rs
        doggo
        oha
        traceroute
        httpie
        ipcalc

        # Other tools
        dust
        btop
        fastfetch
        glow
        otree
        ripgrep
        nix-tree
        killall
        tokei
        miniserve
        yt-dlp

      ];
    };
}
