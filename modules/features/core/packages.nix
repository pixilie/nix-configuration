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
        ];
    };
in
{
  flake.nixosModules.specialPackages = sharedPackagesConfig;
  flake.homeModules.specialPackages = sharedPackagesConfig;
}
