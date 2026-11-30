{ self, ... }:
{

  flake.nixosModules.vpsServices = {
    imports = [
      self.nixosModules.vpsWakapi
      self.nixosModules.vpsRustical
      self.nixosModules.vpsMonitoring
      self.nixosModules.vpsVocalTimeCounter
      self.nixosModules.vpsKalnu
      self.nixosModules.vpsCalendarSyncer
      self.nixosModules.vpsPostgresqlAccess
      self.nixosModules.vpsMaddy
      self.nixosModules.vpsVaultwarden
      self.nixosModules.vpsStorageBox
      self.nixosModules.vpsImmich
      self.nixosModules.vpsOpencloud
      self.nixosModules.vpsMiniflux
      self.nixosModules.vpsJellyfin
      self.nixosModules.vpsPufferpanel
      self.nixosModules.vpsDawarich
      self.nixosModules.vpsVictorialogs
      self.nixosModules.vpsTangled
      self.nixosModules.vpsForgejo
    ];

    services.caddy.enable = true;

    services.postgresqlBackup = {
      enable = true;
      compression = "zstd";
      startAt = "*-*-* 04:00:00";
    };
  };
}
