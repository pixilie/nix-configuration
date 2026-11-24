{ inputs, ... }:
{

  flake.nixosModules.rpiMonitoring =
    { config, pkgs, ... }:
    let
      inherit (import ../vps/services/_monitoring-public.nix) statusUrl;
      vps = "vps.pixilie.net";
    in
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      sops = {
        defaultSopsFile = ../../../secrets/rpi.yaml;
        age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
        secrets.gatus_env = { };
      };

      systemd.services.vps-ping = {
        description = "Alert through ntfy when ${vps} stops answering pings";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = [
          pkgs.curl
          pkgs.coreutils
          pkgs.iputils
        ];
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          StateDirectory = "vps-ping";
          EnvironmentFile = config.sops.secrets.gatus_env.path;
          AmbientCapabilities = [ "CAP_NET_RAW" ];
          CapabilityBoundingSet = [ "CAP_NET_RAW" ];
        };
        script = ''
          notify() {
            printf '{"topic":"alerts","title":"%s","message":"%s","priority":4,"tags":["%s"]}' "$1" "$2" "$3" |
              curl -fsS --max-time 10 -H "Authorization: Bearer $GATUS_NTFY_TOKEN" -d @- \
                http://${config.services.ntfy-sh.settings.listen-http}/ >/dev/null
          }
          state="$STATE_DIRECTORY/failures"
          failures=$(cat "$state" 2>/dev/null || echo 0)
          if ping -c 3 -W 5 -q ${vps} >/dev/null 2>&1; then
            if [ "$failures" -ge 3 ]; then
              notify "VPS is back" "${vps} answers pings again." white_check_mark
            fi
            echo 0 > "$state"
          else
            failures=$((failures + 1))
            echo "$failures" > "$state"
            if [ "$failures" -eq 3 ]; then
              notify "VPS is down" "${vps} has not answered pings for 3 minutes." rotating_light
            fi
          fi
        '';
      };

      systemd.timers.vps-ping = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2min";
          OnUnitActiveSec = "1min";
        };
      };

      services.caddy.enable = true;

      services.caddy.virtualHosts."status.pixilie.net".extraConfig = ''
        redir ${statusUrl} 302
      '';

      networking.firewall.allowedTCPPorts = [
        80
        443
      ];
      networking.firewall.allowedUDPPorts = [ 443 ];
    };
}
