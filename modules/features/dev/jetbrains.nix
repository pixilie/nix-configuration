{ self, inputs, ... }:
{

  flake.homeModules.jetbrains =
    { pkgs, ... }:
    {
      home.packages = with pkgs.jetbrains; [
        datagrip
        idea
        rider
      ];

      # Rider is flagged insecure in nixpkgs (CVE-2026-111497, CVE-2026-114938)
      # https://github.com/NixOS/nixpkgs/issues/590447
      nixpkgs.config.permittedInsecurePackages = [ "rider-2026.2.4" ];
    };
}
