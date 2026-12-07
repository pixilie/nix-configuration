{ self, inputs, ... }:
let
  sharedPackagesConfig =
    { lib, ... }:
    {
      nixpkgs.config.allowUnfreePredicate =
        pkg:
        builtins.elem (lib.getName pkg) [
          "steam-original"
          "steam"
          "steam-unwrapped"
          "steam-run"
          "lunarclient"
          "discord"
          "discord-unwrapped"
          "claude-code"
          "datagrip"
          "intellij-idea"
          "rider"
        ];
    };
in
{
  flake.nixosModules.specialPackages = sharedPackagesConfig;
  flake.homeModules.specialPackages = sharedPackagesConfig;
}
