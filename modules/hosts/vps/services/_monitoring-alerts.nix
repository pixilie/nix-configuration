{
  lib,
  domain,
  jobs,
}:
let
  threshold = expression: type: value: {
    refId = "THRESHOLD";
    datasourceUid = "__expr__";
    model = {
      refId = "THRESHOLD";
      type = "threshold";
      inherit expression;
      conditions = [
        {
          evaluator = {
            inherit type;
            params = [ value ];
          };
        }
      ];
    };
  };

  metricQuery = refId: expr: {
    inherit refId;
    datasourceUid = "victoriametrics";
    relativeTimeRange = {
      from = 600;
      to = 0;
    };
    model = {
      inherit refId expr;
      instant = true;
      range = false;
    };
  };

  logQuery = refId: expr: {
    inherit refId;
    datasourceUid = "victorialogs";
    relativeTimeRange = {
      from = 86400;
      to = 0;
    };
    model = {
      inherit refId expr;
      queryType = "stats";
    };
  };

  rule =
    {
      uid,
      title,
      data,
      for,
      severity,
      summary,
      link,
      noDataState ? "OK",
    }:
    {
      inherit
        uid
        title
        data
        for
        noDataState
        ;
      condition = "THRESHOLD";
      execErrState = "Error";
      labels = { inherit severity; };
      annotations = {
        inherit summary;
        dashboard = link;
      };
    };

  metricRule =
    {
      expr,
      op ? "gt",
      value,
      ...
    }@args:
    rule (
      removeAttrs args [
        "expr"
        "op"
        "value"
      ]
      // {
        data = [
          (metricQuery "A" expr)
          (threshold "A" op value)
        ];
      }
    );

  errorLevels = ''level:in("emerg", "alert", "crit", "critical", "err", "error")'';
in
{
  groupsFor =
    {
      prefix,
      sel,
      logSel,
      orgSuffix,
      infra,
    }:
    let
      url = path: "https://${domain}${path}${orgSuffix}";
      serviceLink = ''{{ with index $labels "slug" }}${url "/d/service-{{ . }}"}{{ else }}${url "/d/vps"}{{ end }}'';
      unitLogsLink =
        if infra then
          ''https://${domain}/d/logs?var-unit={{ index $labels "_SYSTEMD_UNIT" }}''
        else
          serviceLink;
      vpsLink = url "/d/vps";
      id = name: "${prefix}${name}";
      running = ''systemd_unit_state{state="active", ${sel}, name!~"${jobs}"}'';
    in
    {
      Availability = [
        (metricRule {
          uid = id "probe-down";
          title = "Service unreachable";
          expr = ''min by (service, slug, group, probe) (probe_success{probe!="All components", ${sel}})'';
          op = "lt";
          value = 1;
          for = "3m";
          noDataState = "Alerting";
          severity = "critical";
          summary = ''{{ index $labels "probe" }} ({{ index $labels "service" }}) is not responding correctly'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "probe-slow";
          title = "Service slow to respond";
          expr = "max by (service, slug, probe) (probe_duration_seconds{${sel}})";
          value = 2;
          for = "10m";
          severity = "warning";
          summary = ''{{ index $labels "probe" }} ({{ index $labels "service" }}) takes more than 2 s to answer'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "certificate-expiry";
          title = "Certificate expiring soon";
          expr = "min by (service, slug, probe) (probe_ssl_earliest_cert_expiry{${sel}}) - time()";
          op = "lt";
          value = 604800;
          for = "1h";
          severity = "warning";
          summary = ''The certificate of {{ index $labels "probe" }} expires in less than 7 days'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "http-errors";
          title = "Too many HTTP errors";
          expr = ''(sum by (service, slug) (rate(caddy_http_request_duration_seconds_count{code=~"5..", ${sel}}[5m])) / sum by (service, slug) (rate(caddy_http_request_duration_seconds_count{${sel}}[5m]))) and on (service, slug) (sum by (service, slug) (rate(caddy_http_request_duration_seconds_count{${sel}}[5m])) > 0.05)'';
          value = 0.05;
          for = "10m";
          severity = "warning";
          summary = ''More than 5 % of the HTTP requests to {{ index $labels "service" }} fail with a 5xx error'';
          link = serviceLink;
        })
      ];

      Services = [
        (metricRule {
          uid = id "service-down";
          title = "Service down";
          expr = "max by (service, slug) (${running})";
          op = "lt";
          value = 1;
          for = "3m";
          severity = "critical";
          summary = ''No unit of {{ index $labels "service" }} is running'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "unit-down";
          title = "Service degraded";
          expr = ''(min by (service, slug, name) (${running}) and on (service, slug) (max by (service, slug) (${running}) == 1)) or (1 - max by (service, slug, name) (systemd_unit_state{state="failed", ${sel}, name=~"${jobs}"}))'';
          op = "lt";
          value = 1;
          for = "3m";
          severity = "warning";
          summary = ''{{ index $labels "name" }} is down, {{ index $labels "service" }} is degraded'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "restart-loop";
          title = "Service restarting in a loop";
          expr = "sum by (service, slug, name) (increase(systemd_service_restart_total{${sel}}[15m]))";
          value = 3;
          for = "0m";
          severity = "critical";
          summary = ''{{ index $labels "name" }} ({{ index $labels "service" }}) restarted more than 3 times in 15 minutes'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "oom-kill";
          title = "Service killed for lack of memory";
          expr = "sum by (service, slug, unit) (increase(container_oom_events_total{${sel}}[10m]))";
          value = 0;
          for = "0m";
          severity = "critical";
          summary = ''{{ index $labels "unit" }} ({{ index $labels "service" }}) was killed by the kernel for running out of memory'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "backup-stale";
          title = "Backup too old";
          expr = "time() - max by (service, slug, path) (backup_last_success_timestamp_seconds{${sel}})";
          value = 93600;
          for = "15m";
          severity = "critical";
          summary = ''The last backup {{ index $labels "path" }} ({{ index $labels "service" }}) is more than 26 hours old'';
          link = serviceLink;
        })
      ]
      ++ lib.optionals infra [
        (metricRule {
          uid = id "unit-failed";
          title = "Systemd unit failed";
          expr = ''max by (name) (systemd_unit_state{state="failed", service=""})'';
          value = 0;
          for = "1m";
          severity = "critical";
          summary = ''The systemd unit {{ index $labels "name" }} has failed'';
          link = serviceLink;
        })
        (metricRule {
          uid = id "oom-kernel";
          title = "Process killed for lack of memory";
          expr = "increase(node_vmstat_oom_kill[10m])";
          value = 0;
          for = "0m";
          severity = "warning";
          summary = "The kernel killed a process because the VPS ran out of memory";
          link = vpsLink;
        })
      ];

      Logs = [
        (rule {
          uid = id "log-errors";
          title = "Error spike in the logs";
          data = [
            (logQuery "A" "_time:15m ${logSel} ${errorLevels} | stats by (_SYSTEMD_UNIT) count() errors")
            (logQuery "B" "_time:24h ${logSel} ${errorLevels} | stats by (_SYSTEMD_UNIT) count() errors")
            {
              refId = "C";
              datasourceUid = "__expr__";
              model = {
                refId = "C";
                type = "math";
                expression = "$A >= 20 && $A > 10 * $B / 96";
              };
            }
            (threshold "C" "gt" 0)
          ];
          for = "0m";
          severity = "warning";
          summary = ''{{ index $labels "_SYSTEMD_UNIT" }} logs ten times more errors than usual'';
          link = unitLogsLink;
        })
      ]
      ++ lib.optionals infra [
        (metricRule {
          uid = id "logs-stalled";
          title = "Logs no longer collected";
          expr = "sum(rate(vl_rows_ingested_total[15m]))";
          op = "lt";
          value = 0.001;
          for = "5m";
          noDataState = "Alerting";
          severity = "critical";
          summary = "No log line has reached VictoriaLogs for 15 minutes";
          link = url "/d/logs";
        })
        (rule {
          uid = id "core-dump";
          title = "Process crashed";
          data = [
            (logQuery "A" ''_time:10m {_SYSTEMD_UNIT=~"systemd-coredump@.*"} | stats by (COREDUMP_UNIT) count() dumps'')
            (threshold "A" "gt" 0)
          ];
          for = "0m";
          severity = "warning";
          summary = ''A process crashed and dumped core{{ with index $labels "COREDUMP_UNIT" }} in {{ . }}{{ end }}'';
          link = url "/d/logs";
        })
      ];
    }
    // lib.optionalAttrs infra {
      Resources = [
        (metricRule {
          uid = id "disk-usage";
          title = "VPS disk almost full";
          expr = ''1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}'';
          value = 0.85;
          for = "15m";
          severity = "warning";
          summary = "The VPS disk is more than 85 % full";
          link = vpsLink;
        })
        (metricRule {
          uid = id "disk-forecast";
          title = "VPS disk full within a week";
          expr = ''predict_linear(node_filesystem_avail_bytes{mountpoint="/"}[6h], 7 * 86400)'';
          op = "lt";
          value = 0;
          for = "1h";
          severity = "warning";
          summary = "At the current rate the VPS disk will be full within 7 days";
          link = vpsLink;
        })
        (metricRule {
          uid = id "storagebox-usage";
          title = "Storage Box almost full";
          expr = ''max(1 - node_filesystem_avail_bytes{mountpoint=~"/mnt/storagebox/.+"} / node_filesystem_size_bytes{mountpoint=~"/mnt/storagebox/.+"})'';
          value = 0.85;
          for = "1h";
          severity = "warning";
          summary = "The Storage Box is more than 85 % full";
          link = url "/d/service-storage-box";
        })
        (metricRule {
          uid = id "memory-usage";
          title = "VPS memory almost exhausted";
          expr = "1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes";
          value = 0.9;
          for = "10m";
          severity = "warning";
          summary = "More than 90 % of the VPS memory has been in use for 10 minutes";
          link = vpsLink;
        })
        (metricRule {
          uid = id "swap-usage";
          title = "VPS swap almost exhausted";
          expr = "1 - node_memory_SwapFree_bytes / node_memory_SwapTotal_bytes";
          value = 0.8;
          for = "10m";
          severity = "warning";
          summary = "More than 80 % of the VPS swap has been in use for 10 minutes";
          link = vpsLink;
        })
        (metricRule {
          uid = id "cpu-usage";
          title = "VPS CPU saturated";
          expr = ''1 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m]))'';
          value = 0.9;
          for = "15m";
          severity = "warning";
          summary = "The VPS CPU has been more than 90 % busy for 15 minutes";
          link = vpsLink;
        })
      ];
    };
}
