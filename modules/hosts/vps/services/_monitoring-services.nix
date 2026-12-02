{ lib }:
let
  http =
    {
      host,
      path ? "/",
      expect ? [ ],
      name ? host,
      group ? null,
      critical ? true,
    }:
    {
      prober = "http";
      target = "https://${host}${path}";
      inherit
        name
        expect
        group
        critical
        ;
    };

  tcp =
    {
      name,
      target,
      expect ? [ ],
    }:
    {
      prober = "tcp";
      group = null;
      critical = true;
      inherit name target expect;
    };

  slugify =
    s:
    lib.concatMapStrings (c: if builtins.match "[a-z0-9]" c != null then c else "-") (
      lib.stringToCharacters (lib.toLower s)
    );

  kalnuCheck =
    group: component: name:
    http {
      host = "api.kalnu.fr";
      path = "/api/health/${component}";
      expect = [ ''^\{"component":"${component}","status":"(ok|disabled)"'' ];
      critical = false;
      inherit group name;
    };

  service =
    s:
    let
      full = {
        jobs = [ ];
        hosts = [ ];
        probes = [ ];
        paths = [ ];
        databases = [ ];
        storagebox = [ ];
        backups = [ ];
        filesystem = null;
        status = true;
      }
      // s;
    in
    full
    // {
      slug = slugify s.name;
      systemdUnits = full.units ++ full.jobs;
      probes = map (p: p // { id = "${slugify s.name}_${slugify p.name}"; }) full.probes;
    };
in
map service [
  {
    name = "Kalnu";
    units = [
      "kalnu.service"
      "kalnu-brouter.service"
    ];
    hosts = [
      "kalnu.fr"
      "www.kalnu.fr"
      "api.kalnu.fr"
      "mcp.kalnu.fr"
      "mcp.admin.kalnu.fr"
    ];
    probes = [
      (http {
        host = "api.kalnu.fr";
        path = "/health";
        name = "API (api.kalnu.fr)";
        group = "Endpoints";
      })
      (http {
        host = "kalnu.fr";
        name = "Website (kalnu.fr)";
        group = "Endpoints";
        critical = false;
      })
      (http {
        host = "mcp.kalnu.fr";
        path = "/.well-known/oauth-protected-resource";
        name = "MCP (mcp.kalnu.fr)";
        expect = [ ''"resource":\s*"https://mcp\.kalnu\.fr"'' ];
        group = "Endpoints";
        critical = false;
      })
      (http {
        host = "mcp.admin.kalnu.fr";
        path = "/.well-known/oauth-protected-resource";
        name = "Admin MCP (mcp.admin.kalnu.fr)";
        expect = [ ''"resource":\s*"https://mcp\.admin\.kalnu\.fr"'' ];
        group = "Endpoints";
        critical = false;
      })
      (http {
        host = "status.kalnu.fr";
        path = "/health";
        name = "Status page (status.kalnu.fr)";
        expect = [ ''"status":\s*"UP"'' ];
        group = "Endpoints";
        critical = false;
      })
      (http {
        host = "api.kalnu.fr";
        path = "/api/health/all";
        name = "All components";
        expect = [ ''^\{"status":"ok"'' ];
        group = "Endpoints";
        critical = false;
      })
      (kalnuCheck "Services" "db" "Database")
      (kalnuCheck "Services" "front" "Web app build")
      (kalnuCheck "Services" "mcp" "MCP server")
      (kalnuCheck "Services" "admin_mcp" "Admin MCP server")
      (kalnuCheck "Services" "brouter" "BRouter (GPX routing)")
      (kalnuCheck "Services" "workers" "Background workers")
      (kalnuCheck "Services" "sync" "Data sync")
      (kalnuCheck "Services" "mail" "Outgoing mail (SMTP)")
      (kalnuCheck "Services" "storage" "Storage")
      (kalnuCheck "Sources" "garmin" "Garmin")
      (kalnuCheck "Sources" "coros" "COROS")
      (kalnuCheck "Sources" "suunto" "Suunto")
      (kalnuCheck "Sources" "strava" "Strava")
      (kalnuCheck "Sources" "google_calendar" "Google Calendar")
      (kalnuCheck "Sources" "microsoft_calendar" "Microsoft calendar (Outlook)")
      (kalnuCheck "Sources" "caldav" "CalDAV calendars")
    ];
    paths = [
      "/var/lib/kalnu"
      "/var/lib/kalnu-brouter"
      "/var/cache/kalnu-brouter"
    ];
    databases = [ "kalnu" ];
    backups = [ "/var/backup/postgresql/all.sql.zstd" ];
  }
  {
    name = "Immich";
    units = [
      "immich-server.service"
      "immich-machine-learning.service"
      "redis-immich.service"
    ];
    hosts = [ "photos.pixilie.net" ];
    probes = [
      (http {
        host = "photos.pixilie.net";
        path = "/api/server/ping";
        expect = [ ''"res":\s*"pong"'' ];
      })
    ];
    paths = [
      "/var/lib/immich"
      "/var/cache/immich"
      "/var/lib/redis-immich"
    ];
    databases = [ "immich" ];
    storagebox = [ "/mnt/storagebox/immich" ];
  }
  {
    name = "OpenCloud";
    units = [ "opencloud.service" ];
    hosts = [ "cloud.pixilie.net" ];
    probes = [
      (http {
        host = "cloud.pixilie.net";
        path = "/status.php";
        expect = [
          ''"installed":\s*true''
          ''"maintenance":\s*false''
        ];
      })
    ];
    paths = [ "/var/lib/opencloud" ];
    storagebox = [ "/mnt/storagebox/opencloud" ];
  }
  {
    name = "Jellyfin";
    units = [ "jellyfin.service" ];
    hosts = [ "media.pixilie.net" ];
    probes = [
      (http {
        host = "media.pixilie.net";
        path = "/health";
        expect = [ "Healthy" ];
      })
    ];
    paths = [
      "/var/lib/jellyfin"
      "/var/cache/jellyfin"
    ];
    storagebox = [ "/mnt/storagebox/jellyfin" ];
  }
  {
    name = "Tangled";
    units = [ "knot-rs.service" ];
    hosts = [ "knot.pixilie.net" ];
    probes = [
      (http {
        host = "knot.pixilie.net";
        path = "/xrpc/_health";
      })
      (tcp {
        name = "SSH";
        target = "127.0.0.1:22";
        expect = [ "^SSH-2\\.0-" ];
      })
    ];
    paths = [ "/var/lib/knot" ];
    storagebox = [ "/mnt/storagebox/tangled" ];
  }
  {
    name = "Forgejo";
    units = [ "forgejo.service" ];
    jobs = [ "forgejo-mirror-sync.service" ];
    hosts = [ "forge.pixilie.net" ];
    probes = [
      (http {
        host = "forge.pixilie.net";
        path = "/api/healthz";
        expect = [ ''"status":\s*"pass"'' ];
      })
    ];
    paths = [ "/var/lib/forgejo" ];
  }
  {
    name = "Dawarich";
    units = [
      "dawarich-web.service"
      "dawarich-sidekiq-all.service"
      "redis-dawarich.service"
    ];
    hosts = [ "maps.pixilie.net" ];
    probes = [
      (http {
        host = "maps.pixilie.net";
        path = "/api/v1/health";
        expect = [ ''"status":\s*"ok"'' ];
      })
    ];
    paths = [
      "/var/lib/dawarich"
      "/var/cache/dawarich"
      "/var/lib/redis-dawarich"
    ];
    databases = [ "dawarich" ];
  }
  {
    name = "Vaultwarden";
    units = [ "vaultwarden.service" ];
    hosts = [ "vault.pixilie.net" ];
    probes = [
      (http {
        host = "vault.pixilie.net";
        path = "/alive";
      })
    ];
    paths = [
      "/var/lib/vaultwarden"
      "/var/backup/vaultwarden"
    ];
    backups = [ "/var/backup/vaultwarden/db.sqlite3" ];
  }
  {
    name = "Miniflux";
    units = [ "miniflux.service" ];
    hosts = [ "rss.pixilie.net" ];
    probes = [
      (http {
        host = "rss.pixilie.net";
        path = "/healthcheck";
        expect = [ "^OK" ];
      })
    ];
    databases = [ "miniflux" ];
  }
  {
    name = "Wakapi";
    units = [ "wakapi.service" ];
    hosts = [ "wakapi.pixilie.net" ];
    probes = [
      (http {
        host = "wakapi.pixilie.net";
        path = "/api/health";
        expect = [
          "app=1"
          "db=1"
        ];
      })
    ];
    paths = [ "/var/lib/wakapi" ];
  }
  {
    name = "Rustical";
    units = [ "rustical.service" ];
    hosts = [ "rustical.pixilie.net" ];
    probes = [
      (http {
        host = "rustical.pixilie.net";
        path = "/ping";
        expect = [ "Pong!" ];
      })
    ];
    paths = [ "/var/lib/rustical" ];
  }
  {
    name = "Calendar Syncer";
    units = [ "calendar-syncer.service" ];
    hosts = [ "calsync.pixilie.net" ];
    probes = [
      (http {
        host = "calsync.pixilie.net";
        path = "/health";
        expect = [ "^ok" ];
      })
    ];
    paths = [ "/var/lib/calendar-syncer" ];
  }
  {
    name = "PufferPanel";
    units = [ "pufferpanel.service" ];
    hosts = [ "games.pixilie.net" ];
    probes = [ (http { host = "games.pixilie.net"; }) ];
    paths = [ "/var/lib/pufferpanel" ];
  }
  {
    name = "Vocal Time Counter";
    units = [ "vocal-time-counter.service" ];
    paths = [ "/var/lib/vocal-time-counter" ];
  }
  {
    name = "Maddy";
    units = [ "maddy.service" ];
    probes = [
      (tcp {
        name = "SMTP";
        target = "127.0.0.1:587";
        expect = [ "^220 " ];
      })
    ];
    paths = [ "/var/lib/maddy" ];
  }
  {
    name = "PostgreSQL";
    status = false;
    units = [ "postgresql.service" ];
    paths = [
      "/var/lib/postgresql"
      "/var/backup/postgresql"
    ];
    backups = [ "/var/backup/postgresql/all.sql.zstd" ];
  }
  {
    name = "Caddy";
    status = false;
    units = [ "caddy.service" ];
    paths = [ "/var/lib/caddy" ];
  }
  {
    name = "Storage Box";
    units = map (n: "mnt-storagebox-${n}.mount") [
      "immich"
      "opencloud"
      "jellyfin"
      "tangled"
    ];
    filesystem = "/mnt/storagebox/immich";
  }
  {
    name = "Monitoring";
    units = [
      "grafana.service"
      "victoriametrics.service"
      "victorialogs.service"
      "systemd-journal-upload.service"
      "prometheus-node-exporter.service"
      "prometheus-systemd-exporter.service"
      "prometheus-blackbox-exporter.service"
      "cadvisor.service"
    ];
    hosts = [ "monitoring.pixilie.net" ];
    probes = [
      (http {
        host = "monitoring.pixilie.net";
        path = "/api/health";
        expect = [ ''"database":\s*"ok"'' ];
      })
      (http {
        host = "ntfy.pixilie.net";
        path = "/v1/health";
        expect = [ ''"healthy":\s*true'' ];
      })
    ];
    paths = [
      "/var/lib/grafana"
      "/var/lib/victoriametrics"
      "/var/lib/victorialogs"
    ];
  }
]
