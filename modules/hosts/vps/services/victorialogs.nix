{ ... }:
{

  flake.nixosModules.vpsVictorialogs =
    let
      listen = "127.0.0.1:9428";
    in
    {
      services.victorialogs = {
        enable = true;
        listenAddress = listen;
        extraOptions = [
          "-retentionPeriod=30d"
          "-retention.maxDiskSpaceUsageBytes=5GiB"
        ];
      };

      services.journald.upload = {
        enable = true;
        settings.Upload.URL = "http://${listen}/insert/journald";
      };
    };
}
