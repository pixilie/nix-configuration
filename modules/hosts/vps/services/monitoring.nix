{ ... }:
{

  flake.nixosModules.vpsMonitoring =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ./_monitoring-public.nix) domain statusToken statusUrl;

      ports = {
        grafana = 3020;
        victoriametrics = 8428;
        victorialogs = 9428;
        node = 19100;
        systemd = 9558;
        blackbox = 19115;
        cadvisor = 9080;
        kalnuMetrics = 18428;
        kalnuLogs = 19428;
      };

      alertRecipients = {
        pixilie = [ "kristen.couty@gmail.com" ];
        kalnu = [
          "kristen.couty@gmail.com"
          "alexandre.houard@gmail.com"
        ];
      };

      emailReceiver = uid: addresses: {
        inherit uid;
        type = "email";
        disableResolveMessage = false;
        settings = {
          addresses = lib.concatStringsSep ";" addresses;
          singleEmail = false;
          subject = ''{{ if eq .Status "firing" }}[{{ .CommonLabels.severity | toUpper }}]{{ else }}[RESOLVED]{{ end }} {{ .CommonLabels.alertname }}{{ with .CommonLabels.service }} · {{ . }}{{ end }}'';
          message = ''
            {{ range .Alerts }}{{ if eq .Status "firing" }}Firing{{ else }}Resolved{{ end }}: {{ .Annotations.summary }}
            {{ with .Annotations.dashboard }}Dashboard: {{ . }}{{ end }}

            {{ end }}'';
        };
      };

      alertPolicy = receiver: {
        inherit receiver;
        group_by = [
          "alertname"
          "service"
        ];
        group_wait = "30s";
        group_interval = "5m";
        repeat_interval = "4h";
        routes = [
          {
            inherit receiver;
            object_matchers = [
              [
                "severity"
                "="
                "warning"
              ]
            ];
            repeat_interval = "24h";
          }
        ];
      };

      alertGroups = (import ./_monitoring-alerts.nix { inherit lib domain jobs; }).groupsFor;

      mainAlerts = alertGroups {
        prefix = "";
        sel = ''service!="", service!="${kalnu.name}"'';
        logSel = ''{_SYSTEMD_UNIT!~"${kalnu.slug}.*"}'';
        orgSuffix = "";
        infra = true;
      };

      kalnuAlerts = {
        folder = "kalnu-alerts";
        groups =
          lib.mapAttrsToList
            (title: rules: {
              inherit title;
              folderUid = "kalnu-alerts";
              interval = 60;
              rules = map (
                r:
                r
                // {
                  folderUID = "kalnu-alerts";
                  ruleGroup = title;
                  orgID = kalnuOrg.id;
                }
              ) rules;
            })
            (alertGroups {
              prefix = "kalnu-";
              sel = ''service="${kalnu.name}"'';
              logSel = "";
              orgSuffix = "?orgId=${toString kalnuOrg.id}";
              infra = false;
            });
        contactPoint = {
          uid = "kalnu-alerts";
          name = "Kalnu";
        }
        // emailReceiver "kalnu-alerts" alertRecipients.kalnu;
        policy = alertPolicy "Kalnu";
      };

      textfileDir = "/var/lib/node-exporter-textfile";

      kalnu = lib.findFirst (s: s.slug == "kalnu") null catalog;

      kalnuOrg = {
        name = "Kalnu";
        id = 2;
      };

      kalnuDatasources = [
        {
          name = "VictoriaMetrics";
          type = "prometheus";
          uid = "victoriametrics";
          access = "proxy";
          url = "http://127.0.0.1:${toString ports.kalnuMetrics}";
          isDefault = true;
          jsonData = {
            timeInterval = "15s";
            httpMethod = "POST";
            prometheusType = "Prometheus";
          };
        }
        {
          name = "VictoriaLogs";
          type = "victoriametrics-logs-datasource";
          uid = "victorialogs";
          access = "proxy";
          url = "http://127.0.0.1:${toString ports.kalnuLogs}";
          jsonData.maxLines = 1000;
        }
      ];

      kalnuStreamFilter = lib.escapeURL "{_SYSTEMD_UNIT in(${
        lib.concatMapStringsSep "," (u: ''"${u}"'') kalnu.systemdUnits
      })}";

      diskUsage =
        location: entries:
        pkgs.writeShellScript "service-disk-usage-${lib.toLower (lib.replaceStrings [ " " ] [ "-" ] location)}" ''
          set -u
          out=$(mktemp -p ${textfileDir})
          trap 'rm -f "$out"' EXIT
          emit() {
            printf 'service_disk_usage_bytes{service="%s",slug="%s",location="%s",path="%s"} %s\n' "$@" >> "$out"
          }
          measure() {
            local real size
            real=$(realpath -e "$4" 2>/dev/null) || return 0
            size=$(du -sx -B1 "$real" 2>/dev/null | cut -f1) || return 0
            [ -n "$size" ] && emit "$1" "$2" "$3" "$4" "$size"
          }
          ${lib.concatMapStrings (e: ''
            measure ${
              lib.escapeShellArgs [
                e.service
                e.slug
                location
                e.path
              ]
            }
          '') entries}
          ${lib.optionalString (location == "VPS") ''
            ${lib.concatMapStrings (e: ''
              if stamp=$(stat -c %Y ${lib.escapeShellArg e.path} 2>/dev/null); then
                printf 'backup_last_success_timestamp_seconds{service="%s",slug="%s",path="%s"} %s\n' ${
                  lib.escapeShellArgs [
                    e.service
                    e.slug
                    e.path
                  ]
                } "$stamp" >> "$out"
              fi
            '') (entriesFor "backups")}
            runuser -u postgres -- psql -Atc "select datname, pg_database_size(datname) from pg_database where not datistemplate" -F ' ' |
              while read -r db size; do
                case "$db" in
                  ${lib.concatMapStrings (
                    s:
                    lib.concatMapStrings (db: ''
                      ${lib.escapeShellArg db}) printf 'service_disk_usage_bytes{service="%s",slug="%s",location="PostgreSQL",path="%s"} %s\n' ${
                        lib.escapeShellArgs [
                          s.name
                          s.slug
                        ]
                      } "$db" "$size" >> "$out" ;;
                    '') s.databases
                  ) catalog}
                esac
              done
          ''}
          chmod 0644 "$out"
          mv "$out" ${textfileDir}/services-${lib.toLower (lib.replaceStrings [ " " ] [ "-" ] location)}.prom
          trap - EXIT
        '';

      entriesFor =
        field:
        lib.concatMap (
          s:
          map (path: {
            service = s.name;
            inherit (s) slug;
            inherit path;
          }) s.${field}
        ) catalog;

      catalog = import ./_monitoring-services.nix { inherit lib; };
      jobs = lib.replaceStrings [ "\\" ] [ "\\\\" ] (
        lib.concatMapStringsSep "|" lib.escapeRegex (lib.concatMap (s: s.jobs) catalog)
      );
      probes = lib.concatMap (
        s:
        map (
          p:
          p
          // {
            inherit (s) slug;
            service = s.name;
          }
        ) s.probes
      ) catalog;

      alternation = values: "(${lib.concatMapStringsSep "|" lib.escapeRegex values})";

      toService =
        label: field: pattern:
        lib.concatMap (
          s:
          map
            (target: {
              source_labels = [ label ];
              regex = pattern (alternation s.${field});
              target_label = target;
              replacement = if target == "service" then s.name else s.slug;
            })
            [
              "service"
              "slug"
            ]
        ) (lib.filter (s: s.${field} != [ ]) catalog);

      local = port: [ { targets = [ "127.0.0.1:${toString port}" ]; } ];

      blackboxModule =
        p:
        if p.prober == "http" then
          {
            prober = "http";
            timeout = "10s";
            http = {
              preferred_ip_protocol = "ip4";
              ip_protocol_fallback = false;
              follow_redirects = true;
              fail_if_not_ssl = true;
            }
            // lib.optionalAttrs (p.expect != [ ]) { fail_if_body_not_matches_regexp = p.expect; };
          }
        else
          {
            prober = "tcp";
            timeout = "5s";
            tcp = {
              preferred_ip_protocol = "ip4";
            }
            // lib.optionalAttrs (p.expect != [ ]) {
              query_response = map (e: { expect = e; }) p.expect;
            };
          };

      dashboardSet = import ./_grafana-dashboards.nix { inherit lib catalog jobs; };

      dashboards = pkgs.linkFarm "grafana-dashboards" (
        lib.mapAttrsToList (name: dashboard: {
          name = "${name}.json";
          path = pkgs.writeText "${name}.json" (builtins.toJSON dashboard);
        }) dashboardSet.provisioned
      );

      secretFile = name: "$__file{${config.sops.secrets.${name}.path}}";

      grafanaUrl = "http://127.0.0.1:${toString ports.grafana}";

      grafanaSetup = {
        description = "Configure Grafana: public status page and the Kalnu organisation";
        after = [ "grafana.service" ];
        requires = [ "grafana.service" ];
        wantedBy = [ "grafana.service" ];
        path = [
          pkgs.curl
          pkgs.coreutils
          pkgs.jq
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          DynamicUser = true;
          LoadCredential = [
            "admin:${config.sops.secrets.grafana_admin_password.path}"
            "provisioning:${config.sops.secrets.grafana_provisioning_password.path}"
          ];
        };
        script = ''
          set -euo pipefail
          B=${grafanaUrl}
          initial="kristen:$(cat "$CREDENTIALS_DIRECTORY/admin")"
          self="provisioning:$(cat "$CREDENTIALS_DIRECTORY/provisioning")"
          call() {
            local auth=$1
            shift
            curl -fsS --max-time 10 -u "$auth" -H "Content-Type: application/json" "$@"
          }
          api() { call "$self" "$@"; }

          for _ in $(seq 60); do
            curl -fsS --max-time 2 $B/api/health >/dev/null && break
            sleep 1
          done

          if ! api $B/api/user >/dev/null 2>&1; then
            if ! call "$initial" $B/api/user >/dev/null 2>&1; then
              echo "cannot log in as provisioning, nor as kristen with the initial admin password" >&2
              exit 1
            fi
            id=$(jq -n --arg pw "$(cat "$CREDENTIALS_DIRECTORY/provisioning")" \
              '{name: "Provisioning", login: "provisioning", email: "provisioning@localhost", password: $pw}' |
              call "$initial" -X POST $B/api/admin/users -d @- | jq -r .id)
            call "$initial" -X PUT $B/api/admin/users/$id/permissions -d '{"isGrafanaAdmin":true}' >/dev/null
          fi

          admin_of() {
            local login
            login=$(api $B/api/users/$2 | jq -r .login)
            api -X POST $B/api/orgs/$1/users -d "{\"loginOrEmail\":\"$login\",\"role\":\"Admin\"}" >/dev/null 2>&1 ||
              api -X PATCH $B/api/orgs/$1/users/$2 -d '{"role":"Admin"}' >/dev/null
          }
          me=$(api $B/api/user | jq -r .id)
          owner=1
          admin_of 1 $me
          main() { api -H "X-Grafana-Org-Id: 1" "$@"; }

          status=$B/api/dashboards/uid/status/public-dashboards
          published=false
          for _ in $(seq 30); do
            if main "$status" >/dev/null 2>&1 || main -X POST "$status" \
              -d '{"accessToken":"${statusToken}","isEnabled":true,"share":"public","timeSelectionEnabled":true,"annotationsEnabled":false}' >/dev/null 2>&1; then
              published=true
              break
            fi
            sleep 2
          done
          $published

          api -X PUT $B/api/orgs/1 -d '{"name":"pixilie.net"}' >/dev/null

          org=$(api $B/api/orgs/name/${kalnuOrg.name} 2>/dev/null | jq -r .id) ||
            org=$(api -X POST $B/api/orgs -d '{"name":"${kalnuOrg.name}"}' | jq -r .orgId)
          if [ "$org" != "${toString kalnuOrg.id}" ]; then
            echo "the ${kalnuOrg.name} organisation has id $org, users.auto_assign_org_id expects ${toString kalnuOrg.id}" >&2
            exit 1
          fi
          admin_of $org $me
          admin_of $org $owner

          inorg() { api -H "X-Grafana-Org-Id: $org" "$@"; }

          jq -c '.[]' ${pkgs.writeText "kalnu-datasources.json" (builtins.toJSON kalnuDatasources)} |
            while read -r ds; do
              uid=$(jq -r .uid <<<"$ds")
              if inorg $B/api/datasources/uid/$uid >/dev/null 2>&1; then
                inorg -X PUT $B/api/datasources/uid/$uid -d "$ds" >/dev/null
              else
                inorg -X POST $B/api/datasources -d "$ds" >/dev/null
              fi
            done

          jq -c '{dashboard: (. + {id: null}), overwrite: true, folderUid: ""}' \
            ${pkgs.writeText "kalnu-dashboard.json" (builtins.toJSON dashboardSet.kalnu)} |
            inorg -X POST $B/api/dashboards/db -d @- >/dev/null
          inorg -X PUT $B/api/org/preferences -d '{"homeDashboardUID":"${dashboardSet.kalnu.uid}"}' >/dev/null

          if ! inorg $B/api/folders/${kalnuAlerts.folder} >/dev/null 2>&1; then
            inorg -X POST $B/api/folders -d '{"uid":"${kalnuAlerts.folder}","title":"Alerts"}' >/dev/null
          fi
          contact=${pkgs.writeText "kalnu-contact-point.json" (builtins.toJSON kalnuAlerts.contactPoint)}
          if inorg $B/api/v1/provisioning/contact-points | jq -e 'any(.[]; .uid == "${kalnuAlerts.contactPoint.uid}")' >/dev/null; then
            inorg -X PUT $B/api/v1/provisioning/contact-points/${kalnuAlerts.contactPoint.uid} -d @$contact >/dev/null
          else
            inorg -X POST $B/api/v1/provisioning/contact-points -d @$contact >/dev/null
          fi
          inorg -X PUT $B/api/v1/provisioning/policies \
            -d @${pkgs.writeText "kalnu-policy.json" (builtins.toJSON kalnuAlerts.policy)} >/dev/null
          for group in ${
            lib.concatMapStringsSep " " (
              g: pkgs.writeText "kalnu-rules-${lib.toLower g.title}.json" (builtins.toJSON g)
            ) kalnuAlerts.groups
          }; do
            title=$(jq -r .title "$group")
            inorg -X PUT "$B/api/v1/provisioning/folder/${kalnuAlerts.folder}/rule-groups/$title" -d @"$group" >/dev/null
          done
        '';
      };
    in
    {
      sops.secrets =
        lib.genAttrs
          [
            "grafana_admin_password"
            "grafana_secret_key"
            "grafana_provisioning_password"
          ]
          (_: {
            owner = "grafana";
            restartUnits = [ "grafana.service" ];
          });

      sops.templates."grafana-smtp-password" = {
        owner = "grafana";
        restartUnits = [ "grafana.service" ];
        content = config.sops.placeholder.maddy_noreply_password;
      };

      services.victoriametrics = {
        enable = true;
        listenAddress = "127.0.0.1:${toString ports.victoriametrics}";
        retentionPeriod = "90d";
        extraOptions = [ "-memory.allowedBytes=512MiB" ];
        prometheusConfig = {
          global.scrape_interval = "15s";
          scrape_configs = [
            {
              job_name = "node";
              static_configs = local ports.node;
            }
            {
              job_name = "systemd";
              static_configs = local ports.systemd;
              metric_relabel_configs = toService "name" "systemdUnits" lib.id;
            }
            {
              job_name = "cadvisor";
              static_configs = local ports.cadvisor;
              metric_relabel_configs = [
                {
                  source_labels = [ "__name__" ];
                  regex = "container_(cpu_usage_seconds_total|memory_working_set_bytes|memory_rss|blkio_device_usage_total|oom_events_total)";
                  action = "keep";
                }
                {
                  source_labels = [ "id" ];
                  regex = "/system\\.slice/(?:[^/]+\\.slice/)?[^/]+\\.(?:service|mount)";
                  action = "keep";
                }
                {
                  source_labels = [ "id" ];
                  regex = "/system\\.slice/(?:[^/]+\\.slice/)?([^/]+)";
                  target_label = "unit";
                  replacement = "$1";
                }
              ]
              ++ toService "id" "systemdUnits" (units: "/system\\.slice/(?:[^/]+\\.slice/)?${units}");
            }
            {
              job_name = "caddy";
              static_configs = local 2019;
              metric_relabel_configs = toService "host" "hosts" lib.id;
            }
          ]
          ++
            map
              (critical: {
                job_name = if critical then "blackbox" else "blackbox-checks";
                metrics_path = "/probe";
                scrape_interval = if critical then "30s" else "60s";
                scrape_timeout = "15s";
                static_configs = map (p: {
                  targets = [ p.target ];
                  labels = {
                    inherit (p) service slug;
                    probe = p.name;
                    critical = lib.boolToString p.critical;
                    __param_module = p.id;
                  }
                  // lib.optionalAttrs (p.group != null) { inherit (p) group; };
                }) (lib.filter (p: p.critical == critical) probes);
                relabel_configs = [
                  {
                    source_labels = [ "__address__" ];
                    target_label = "__param_target";
                  }
                  {
                    source_labels = [ "__param_target" ];
                    target_label = "instance";
                  }
                  {
                    target_label = "__address__";
                    replacement = "127.0.0.1:${toString ports.blackbox}";
                  }
                ];
              })
              [
                true
                false
              ]
          ++ [
            {
              job_name = "monitoring";
              static_configs = [
                {
                  targets = map (p: "127.0.0.1:${toString p}") [
                    ports.victoriametrics
                    ports.victorialogs
                    ports.grafana
                  ];
                }
              ];
            }
          ];
        };
      };

      services.prometheus.exporters = {
        node = {
          enable = true;
          listenAddress = "127.0.0.1";
          port = ports.node;
          enabledCollectors = [ "processes" ];
          extraFlags = [ "--collector.textfile.directory=${textfileDir}" ];
        };
        systemd = {
          enable = true;
          listenAddress = "127.0.0.1";
          port = ports.systemd;
          extraFlags = [
            "--systemd.collector.enable-restart-count"
            "--systemd.collector.enable-ip-accounting"
            "--systemd.collector.unit-exclude=.+[.](device|scope|slice)"
          ];
        };
        blackbox = {
          enable = true;
          listenAddress = "127.0.0.1";
          port = ports.blackbox;
          configFile = pkgs.writeText "blackbox.json" (
            builtins.toJSON {
              modules = lib.listToAttrs (map (p: lib.nameValuePair p.id (blackboxModule p)) probes);
            }
          );
        };
      };

      systemd.tmpfiles.rules = [ "d ${textfileDir} 0755 root root -" ];

      systemd.services =
        lib.mapAttrs
          (_: script: {
            description = "Measure the disk space used by each service";
            after = [
              "remote-fs.target"
              "postgresql.service"
            ];
            path = [
              pkgs.coreutils
              pkgs.util-linux
              config.services.postgresql.package
            ];
            serviceConfig = {
              Type = "oneshot";
              ExecStart = script;
              Nice = 19;
              IOSchedulingClass = "idle";
            };
          })
          {
            service-disk-usage = diskUsage "VPS" (entriesFor "paths");
            service-disk-usage-storagebox = diskUsage "Storage Box" (entriesFor "storagebox");
          }
        // {
          grafana-setup = grafanaSetup;
        };

      systemd.timers = {
        service-disk-usage = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnActiveSec = "1min";
            OnUnitActiveSec = "15min";
          };
        };
        service-disk-usage-storagebox = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnActiveSec = "5min";
            OnCalendar = "*-*-* 03:00:00";
            Persistent = true;
          };
        };
      };

      services.cadvisor = {
        enable = true;
        listenAddress = "127.0.0.1";
        port = ports.cadvisor;
        extraOptions = [
          "--docker_only=true"
          "--raw_cgroup_prefix_whitelist=/system.slice/"
          "--enable_metrics=cpu,memory,diskIO,oom_event"
          "--housekeeping_interval=15s"
          "--store_container_labels=false"
        ];
      };

      services.caddy.globalConfig = ''
        metrics {
          per_host
        }
      '';

      services.grafana = {
        enable = true;
        declarativePlugins = with pkgs.grafanaPlugins; [
          prometheus
          victoriametrics-logs-datasource
        ];
        settings = {
          server = {
            http_addr = "127.0.0.1";
            http_port = ports.grafana;
            inherit domain;
            root_url = "https://${domain}/";
          };
          security = {
            admin_user = "kristen";
            admin_password = secretFile "grafana_admin_password";
            secret_key = secretFile "grafana_secret_key";
            cookie_secure = true;
            disable_gravatar = true;
          };
          users = {
            allow_sign_up = false;
            allow_org_create = false;
            auto_assign_org = true;
            auto_assign_org_id = kalnuOrg.id;
            auto_assign_org_role = "Viewer";
            viewers_can_edit = false;
            default_language = "en-US";
          };
          smtp = {
            enabled = true;
            host = "127.0.0.1:587";
            user = "noreply@pixilie.net";
            password = "$__file{${config.sops.templates."grafana-smtp-password".path}}";
            from_address = "noreply@pixilie.net";
            from_name = "Monitoring Pixilie";
            startTLS_policy = "NoStartTLS";
          };
          analytics = {
            reporting_enabled = false;
            check_for_updates = false;
            check_for_plugin_updates = false;
            feedback_links_enabled = false;
          };
          news.news_feed_enabled = false;
          public_dashboards.enabled = true;
          dashboards.default_home_dashboard_path = "${dashboards}/vps.json";
        };

        provision = {
          enable = true;
          datasources.settings = {
            apiVersion = 1;
            prune = true;
            datasources = [
              {
                name = "VictoriaMetrics";
                type = "prometheus";
                uid = "victoriametrics";
                url = "http://127.0.0.1:${toString ports.victoriametrics}";
                isDefault = true;
                editable = false;
                jsonData = {
                  timeInterval = "15s";
                  httpMethod = "POST";
                  prometheusType = "Prometheus";
                };
              }
              {
                name = "VictoriaLogs";
                type = "victoriametrics-logs-datasource";
                uid = "victorialogs";
                url = "http://127.0.0.1:${toString ports.victorialogs}";
                editable = false;
                jsonData.maxLines = 1000;
              }
            ];
          };

          dashboards.settings = {
            apiVersion = 1;
            providers = [
              {
                name = "vps";
                type = "file";
                disableDeletion = true;
                allowUiUpdates = false;
                options = {
                  path = dashboards;
                  foldersFromFilesStructure = false;
                };
              }
            ];
          };

          alerting = {
            contactPoints.settings = {
              apiVersion = 1;
              deleteContactPoints =
                map
                  (uid: {
                    orgId = 1;
                    inherit uid;
                  })
                  [
                    "email"
                    "notify-ntfy"
                    "kalnu-ntfy"
                    "kalnu-email"
                  ];
              contactPoints = [
                {
                  orgId = 1;
                  name = "pixilie.net";
                  receivers = [ (emailReceiver "notify-email" alertRecipients.pixilie) ];
                }
              ];
            };

            policies.settings = {
              apiVersion = 1;
              policies = [ ({ orgId = 1; } // alertPolicy "pixilie.net") ];
            };

            rules.settings = {
              apiVersion = 1;
              groups = lib.mapAttrsToList (name: rules: {
                orgId = 1;
                inherit name rules;
                folder = "Alerts";
                interval = "1m";
              }) mainAlerts;
            };
          };
        };
      };

      services.caddy.virtualHosts.${domain}.extraConfig = ''
        encode zstd gzip
        respond /metrics 404
        reverse_proxy 127.0.0.1:${toString ports.grafana}
      '';

      services.caddy.virtualHosts."status.pixilie.net".extraConfig = ''
        redir ${statusUrl} 302
      '';

      services.caddy.virtualHosts."http://127.0.0.1:${toString ports.kalnuMetrics}".extraConfig = ''
        bind 127.0.0.1
        @read path /api/v1/query /api/v1/query_range /api/v1/series /api/v1/labels /api/v1/label/*/values /api/v1/metadata /api/v1/status/buildinfo
        handle @read {
          rewrite * {path}?{query}&extra_label=slug%3D${kalnu.slug}
          reverse_proxy 127.0.0.1:${toString ports.victoriametrics}
        }
        respond 403
      '';

      services.caddy.virtualHosts."http://127.0.0.1:${toString ports.kalnuLogs}".extraConfig = ''
        bind 127.0.0.1
        @read path /select/logsql/*
        handle @read {
          rewrite * {path}?{query}&extra_stream_filters=${kalnuStreamFilter}
          reverse_proxy 127.0.0.1:${toString ports.victorialogs}
        }
        respond 403
      '';
    };
}
