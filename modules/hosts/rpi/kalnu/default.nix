{ self, ... }:
{

  flake.nixosModules.rpiKalnu = {
    imports = [
      self.nixosModules.rpiKalnuGatus
    ];
  };
}
