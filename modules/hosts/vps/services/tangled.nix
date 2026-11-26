{ inputs, ... }:
{

  flake.nixosModules.vpsTangled =
    { config, ... }:
    let
      domain = "knot.pixilie.net";
      ownerDid = "did:plc:uwpegu45kwouaymymzu4nwou";
      storageRoot = "/mnt/storagebox/tangled";
      cfg = config.services.tangled.knot-rs;
    in
    {
      imports = [ inputs.tangled.nixosModules.knot-rs ];

      sops.secrets.knot_master_key = { };

      sops.templates."knot.env" = {
        owner = cfg.user;
        restartUnits = [ "knot-rs.service" ];
        content = ''
          KNOT_MASTER_KEY=${config.sops.placeholder.knot_master_key}
        '';
      };

      services.tangled.knot-rs = {
        enable = true;
        environmentFile = config.sops.templates."knot.env".path;
        settings = {
          server = {
            hostname = domain;
            admins = [ ownerDid ];
            ssh_listen_addr = "[::]:2222";
          };
          repo.scan_path = "${storageRoot}/repos";
          lfs.store_path = "${storageRoot}/lfs";
          git.object_format = "sha1";
          atproto.plc_directory = "https://plc.directory";
          contact.email = "kristen@pixilie.net";
          xrpc = {
            trusted_proxy_header = "x-forwarded-for";
            trusted_proxies = [
              "127.0.0.1"
              "::1"
            ];
          };
        };
      };

      systemd.services.knot-rs.unitConfig.RequiresMountsFor = [ storageRoot ];

      services.caddy.virtualHosts.${domain}.extraConfig = ''
        reverse_proxy ${cfg.settings.server.listen_addr}
      '';
    };
}
