{
  lib,
  catalog,
  jobs,
}:
let
  vm = {
    type = "prometheus";
    uid = "victoriametrics";
  };
  vl = {
    type = "victoriametrics-logs-datasource";
    uid = "victorialogs";
  };

  withRefs =
    ds:
    lib.imap0 (
      i: t:
      {
        datasource = ds;
        refId = builtins.elemAt (lib.stringToCharacters "ABCDEFGHIJKLMNOP") i;
      }
      // t
    );

  q = expr: legendFormat: {
    inherit expr legendFormat;
    range = true;
    instant = false;
  };

  qi = expr: {
    inherit expr;
    range = false;
    instant = true;
    format = "table";
  };

  lq = expr: legendFormat: {
    inherit expr legendFormat;
    queryType = "statsRange";
  };

  steps =
    base: rest:
    [
      {
        color = base;
        value = null;
      }
    ]
    ++ map (s: {
      color = builtins.elemAt s 1;
      value = builtins.elemAt s 0;
    }) rest;

  prop = props: lib.mapAttrsToList (id: value: { inherit id value; }) props;
  byName = name: props: {
    matcher = {
      id = "byName";
      options = name;
    };
    properties = prop props;
  };
  byRegex = re: props: {
    matcher = {
      id = "byRegexp";
      options = re;
    };
    properties = prop props;
  };

  fixed = color: {
    mode = "fixed";
    fixedColor = color;
  };
  dashed = {
    "custom.lineStyle" = {
      fill = "dash";
      dash = [
        10
        10
      ];
    };
    "custom.fillOpacity" = 0;
    "custom.stacking" = {
      mode = "none";
      group = "A";
    };
  };
  negative = {
    "custom.transform" = "negative-Y";
  };

  stateMappings = up: degraded: down: [
    {
      type = "value";
      options = {
        "1" = {
          text = up;
          color = "green";
          index = 0;
        };
        "0" = {
          text = down;
          color = "red";
          index = 2;
        };
      };
    }
    {
      type = "range";
      options = {
        from = 0.01;
        to = 0.99;
        result = {
          text = degraded;
          color = "orange";
          index = 1;
        };
      };
    }
  ];

  upDown = stateMappings "UP" "DEGRADED" "DOWN";

  upThresholds = steps "red" [
    [
      0.5
      "orange"
    ]
    [
      1
      "green"
    ]
  ];

  availability = steps "red" [
    [
      0.99
      "orange"
    ]
    [
      0.999
      "green"
    ]
  ];

  certificate = steps "red" [
    [
      604800
      "orange"
    ]
    [
      1209600
      "green"
    ]
  ];

  latency = steps "green" [
    [
      0.5
      "orange"
    ]
    [
      1
      "red"
    ]
  ];

  usage = steps "green" [
    [
      0.8
      "orange"
    ]
    [
      0.9
      "red"
    ]
  ];

  levelColors = [
    (byRegex "emerg|alert|crit|critical" { color = fixed "dark-red"; })
    (byRegex "err|error" { color = fixed "red"; })
    (byRegex "warn|warning" { color = fixed "orange"; })
    (byName "notice" { color = fixed "green"; })
    (byName "info" { color = fixed "blue"; })
    (byName "debug" { color = fixed "gray"; })
  ];

  stat =
    {
      title,
      targets,
      unit ? "none",
      decimals ? null,
      thresholds ? steps "green" [ ],
      mappings ? [ ],
      colorMode ? "value",
      graphMode ? "none",
      noValue ? null,
      textMode ? "auto",
      calcs ? [ "lastNotNull" ],
    }:
    {
      type = "stat";
      inherit title;
      datasource = vm;
      targets = withRefs vm targets;
      fieldConfig = {
        defaults = {
          inherit unit mappings;
          color.mode = "thresholds";
          thresholds = {
            mode = "absolute";
            steps = thresholds;
          };
        }
        // lib.optionalAttrs (decimals != null) { inherit decimals; }
        // lib.optionalAttrs (noValue != null) { inherit noValue; };
        overrides = [ ];
      };
      options = {
        reduceOptions = {
          inherit calcs;
          fields = "";
          values = false;
        };
        inherit colorMode graphMode textMode;
        justifyMode = "auto";
        orientation = "auto";
        wideLayout = true;
        showPercentChange = false;
      };
    };

  timeseries =
    {
      title,
      targets,
      unit ? "short",
      stack ? false,
      fill ? 10,
      min ? 0,
      max ? null,
      overrides ? [ ],
      legend ? "list",
      calcs ? [ ],
      drawStyle ? "line",
      ds ? vm,
    }:
    {
      type = "timeseries";
      inherit title;
      datasource = ds;
      targets = withRefs ds targets;
      fieldConfig = {
        defaults = {
          inherit unit;
          color.mode = "palette-classic";
          custom = {
            inherit drawStyle;
            lineWidth = 1;
            fillOpacity = fill;
            gradientMode = "none";
            showPoints = "never";
            spanNulls = false;
            lineInterpolation = "linear";
            barAlignment = 0;
            axisBorderShow = false;
            stacking = {
              mode = if stack then "normal" else "none";
              group = "A";
            };
          };
        }
        // lib.optionalAttrs (min != null) { inherit min; }
        // lib.optionalAttrs (max != null) { inherit max; };
        inherit overrides;
      };
      options = {
        legend = {
          displayMode = legend;
          placement = "bottom";
          showLegend = true;
          inherit calcs;
        };
        tooltip = {
          mode = "multi";
          sort = "desc";
        };
      };
    };

  stateTimeline = title: targets: {
    type = "state-timeline";
    inherit title;
    datasource = vm;
    targets = withRefs vm targets;
    fieldConfig = {
      defaults = {
        mappings = upDown;
        color.mode = "thresholds";
        thresholds = {
          mode = "absolute";
          steps = upThresholds;
        };
        custom = {
          fillOpacity = 80;
          lineWidth = 0;
        };
      };
      overrides = [ ];
    };
    options = {
      showValue = "never";
      mergeValues = true;
      alignValue = "left";
      rowHeight = 0.8;
      legend.showLegend = false;
      tooltip.mode = "single";
    };
  };

  table =
    {
      title,
      targets,
      overrides ? [ ],
      transformations ? [ ],
      sortBy ? [ ],
    }:
    {
      type = "table";
      inherit title transformations;
      datasource = vm;
      targets = withRefs vm targets;
      fieldConfig = {
        defaults = {
          custom = {
            align = "auto";
            cellOptions.type = "auto";
            inspect = false;
          };
          color.mode = "thresholds";
          thresholds = {
            mode = "absolute";
            steps = steps "green" [ ];
          };
        };
        inherit overrides;
      };
      options = {
        showHeader = true;
        cellHeight = "sm";
        inherit sortBy;
        footer = {
          show = false;
          reducer = [ "sum" ];
          fields = "";
        };
      };
    };

  merged = names: [
    {
      id = "merge";
      options = { };
    }
    {
      id = "organize";
      options = {
        excludeByName = {
          Time = true;
          slug = true;
        };
        renameByName = names;
      };
    }
  ];

  colored =
    thresholds: props:
    {
      "custom.cellOptions".type = "color-text";
      thresholds = {
        mode = "absolute";
        steps = thresholds;
      };
    }
    // props;

  bargauge =
    {
      title,
      targets,
      unit,
      thresholds,
      min ? null,
      max ? null,
    }:
    {
      type = "bargauge";
      inherit title;
      datasource = vm;
      targets = withRefs vm targets;
      fieldConfig = {
        defaults = {
          inherit unit;
          color.mode = "thresholds";
          thresholds = {
            mode = "absolute";
            steps = thresholds;
          };
        }
        // lib.optionalAttrs (min != null) { inherit min; }
        // lib.optionalAttrs (max != null) { inherit max; };
        overrides = [ ];
      };
      options = {
        orientation = "horizontal";
        displayMode = "gradient";
        valueMode = "color";
        namePlacement = "auto";
        showUnfilled = true;
        sizing = "auto";
        minVizHeight = 16;
        minVizWidth = 8;
        maxVizHeight = 300;
        reduceOptions = {
          calcs = [ "lastNotNull" ];
          fields = "";
          values = false;
        };
      };
    };

  logs = title: expr: {
    type = "logs";
    inherit title;
    datasource = vl;
    targets = withRefs vl [
      {
        inherit expr;
        queryType = "instant";
      }
    ];
    options = {
      showTime = true;
      showLabels = false;
      showCommonLabels = false;
      wrapLogMessage = true;
      prettifyLogMessage = false;
      enableLogDetails = true;
      enableInfiniteScrolling = true;
      dedupStrategy = "none";
      sortOrder = "Descending";
    };
  };

  logVolume =
    title: expr:
    timeseries {
      inherit title;
      ds = vl;
      targets = [ (lq "${expr} | stats by (level) count() logs" "{{level}}") ];
      drawStyle = "bars";
      stack = true;
      fill = 80;
      overrides = levelColors;
    };

  rowPanel = title: {
    type = "row";
    inherit title;
    collapsed = false;
    panels = [ ];
  };

  even =
    h: panels:
    let
      w = 24 / builtins.length panels;
    in
    {
      inherit h;
      panels = map (panel: { inherit w panel; }) panels;
    };

  sized = h: cells: {
    inherit h;
    panels = map (c: {
      w = builtins.elemAt c 0;
      panel = builtins.elemAt c 1;
    }) cells;
  };

  header = title: {
    h = 1;
    panels = [
      {
        w = 24;
        panel = rowPanel title;
      }
    ];
  };

  layout =
    rows:
    let
      place =
        y: row:
        (lib.foldl'
          (acc: cell: {
            x = acc.x + cell.w;
            out = acc.out ++ [
              (
                cell.panel
                // {
                  gridPos = {
                    inherit (acc) x;
                    inherit y;
                    inherit (cell) w;
                    inherit (row) h;
                  };
                }
              )
            ];
          })
          {
            x = 0;
            out = [ ];
          }
          row.panels
        ).out;
    in
    (lib.foldl'
      (acc: row: {
        y = acc.y + row.h;
        panels = acc.panels ++ place acc.y row;
      })
      {
        y = 0;
        panels = [ ];
      }
      (lib.filter (r: r != null) rows)
    ).panels;

  textbox = name: label: default: {
    type = "textbox";
    inherit name label;
    query = default;
    current = {
      text = default;
      value = default;
    };
    options = [
      {
        selected = true;
        text = default;
        value = default;
      }
    ];
    hide = 0;
  };

  link = title: tags: asDropdown: {
    type = "dashboards";
    inherit title tags asDropdown;
    includeVars = false;
    keepTime = true;
    targetBlank = false;
    icon = "external link";
    tooltip = "";
    url = "";
  };

  dashboard =
    {
      uid,
      title,
      rows,
      tags ? [ "vps" ],
      variables ? [ ],
      time ? "now-6h",
      links ? [
        (link "VPS" [ "vps" ] false)
        (link "Services" [ "service" ] true)
      ],
    }:
    {
      inherit
        uid
        title
        tags
        links
        ;
      timezone = "browser";
      editable = false;
      graphTooltip = 1;
      refresh = "30s";
      schemaVersion = 41;
      version = 1;
      fiscalYearStartMonth = 0;
      liveNow = false;
      time = {
        from = time;
        to = "now";
      };
      timepicker = { };
      annotations.list = [ ];
      templating.list = variables;
      panels = lib.imap1 (i: p: p // { id = i; }) (layout rows);
    };

  cores = "count(count by (cpu) (node_cpu_seconds_total))";
  filesystems =
    expr:
    lib.concatMapStringsSep " or "
      (fs: ''max by (fs) (label_replace(${expr fs.match}, "fs", "${fs.name}", "", ""))'')
      [
        {
          name = "VPS";
          match = ''mountpoint="/"'';
        }
        {
          name = "Storage Box";
          match = ''mountpoint=~"/mnt/storagebox/.+"'';
        }
      ];

  ipBytes =
    direction: sel: window:
    "rate(systemd_service_ip_${direction}_bytes{${sel}}[${window}])";

  unitHealth =
    sel:
    ''(systemd_unit_state{${sel}, state="active", name!~"${jobs}"} or (1 - systemd_unit_state{${sel}, state="failed", name=~"${jobs}"}))'';
  unitsUp =
    sel:
    let
      ratio = "avg by (service, slug) (${unitHealth sel})";
    in
    "((ceil(${ratio}) + floor(${ratio})) / 2)";
  probesUp = sel: ''min by (service, slug) (probe_success{${sel}, critical="true"})'';
  serviceUp =
    sel:
    ''min by (service, slug) (label_replace(${unitsUp sel}, "src", "units", "", "") or label_replace(${probesUp sel}, "src", "probes", "", ""))'';
  serviceAvailable = sel: "(${serviceUp sel} > bool 0)";

  journalStream = units: "{_SYSTEMD_UNIT in(${lib.concatMapStringsSep ", " (u: ''"${u}"'') units})}";

  serviceDashboardWith =
    top: s:
    let
      sel = ''service="${s.name}"'';
      hasProbes = s.probes != [ ];
      hasHttpProbes = lib.any (p: p.prober == "http") s.probes;
      critical = ''${sel}, critical="true"'';
      groups = lib.unique (lib.filter (g: g != null) (map (p: p.group) s.probes));
      hasHosts = s.hosts != [ ];
      stream = "${journalStream s.systemdUnits} $search";
    in
    dashboard {
      uid = "service-${s.slug}";
      title = s.name;
      tags = [ "service" ];
      variables = [ (textbox "search" "Log filter" "*") ];
      rows =
        top
        ++ [
          (even 4 [
            (stat {
              title = "Status";
              targets = [ (q (serviceUp sel) "") ];
              mappings = upDown;
              colorMode = "background";
              thresholds = upThresholds;
            })
            (stat {
              title = "Availability";
              targets = [ (q "avg_over_time((${serviceAvailable sel})[$__range:1m])" "") ];
              unit = "percentunit";
              decimals = 2;
              thresholds = availability;
            })
            (stat {
              title = "Uptime";
              targets = [
                (q ''time() - max(systemd_unit_active_enter_time_seconds{${sel}, name!~"${jobs}"})'' "")
              ];
              unit = "dtdurations";
              decimals = 0;
              thresholds = steps "blue" [ ];
            })
            (stat {
              title = "Auto restarts";
              targets = [ (q "round(sum(increase(systemd_service_restart_total{${sel}}[$__range])))" "") ];
              decimals = 0;
              noValue = "0";
              thresholds = steps "green" [
                [
                  1
                  "orange"
                ]
                [
                  5
                  "red"
                ]
              ];
            })
            (stat {
              title = "CPU";
              targets = [ (q "sum(rate(container_cpu_usage_seconds_total{${sel}}[$__rate_interval]))" "") ];
              unit = "percentunit";
              decimals = 1;
              graphMode = "area";
              thresholds = steps "blue" [ ];
            })
            (stat {
              title = "RAM";
              targets = [ (q "sum(container_memory_working_set_bytes{${sel}})" "") ];
              unit = "bytes";
              graphMode = "area";
              thresholds = steps "blue" [ ];
            })
            (stat {
              title = "Network";
              targets = [
                (q "sum(${ipBytes "ingress" sel "$__rate_interval"}) + sum(${ipBytes "egress" sel "$__rate_interval"})" "")
              ];
              unit = "Bps";
              graphMode = "area";
              thresholds = steps "blue" [ ];
            })
            (stat {
              title = "Tasks";
              targets = [ (q "sum(systemd_unit_tasks_current{${sel}})" "") ];
              decimals = 0;
              thresholds = steps "blue" [ ];
            })
          ])
          (even 5 [
            (stateTimeline "Units" [ (q (unitHealth sel) "{{name}}") ])
          ])

          (if groups != [ ] then header "Health checks" else null)
        ]
        ++ map (
          group:
          let
            checks = lib.filter (p: p.group == group) s.probes;
            gsel = ''${sel}, group="${group}"'';
          in
          sized (builtins.length checks + 2) [
            [
              14
              (stat {
                title = group;
                targets = [ (q "min by (probe) (probe_success{${gsel}})" "{{probe}}") ];
                mappings = upDown;
                colorMode = "background";
                thresholds = upThresholds;
                textMode = "value_and_name";
              })
            ]
            [
              10
              (stateTimeline "${group}: history" [ (q "min by (probe) (probe_success{${gsel}})" "{{probe}}") ])
            ]
          ]
        ) groups
        ++ [
          (header "Resources")
          (even 8 [
            (timeseries {
              title = "CPU by unit";
              targets = [
                (q "sum by (unit) (rate(container_cpu_usage_seconds_total{${sel}}[$__rate_interval]))" "{{unit}}")
              ];
              unit = "percentunit";
              stack = true;
              fill = 40;
            })
            (timeseries {
              title = "RAM by unit";
              targets = [ (q "sum by (unit) (container_memory_working_set_bytes{${sel}})" "{{unit}}") ];
              unit = "bytes";
              stack = true;
              fill = 40;
            })
          ])
          (even 8 [
            (timeseries {
              title = "Network by unit";
              targets = [
                (q "sum by (name) (${ipBytes "ingress" sel "$__rate_interval"})" "{{name}} in")
                (q "sum by (name) (${ipBytes "egress" sel "$__rate_interval"})" "{{name}} out")
              ];
              unit = "Bps";
              min = null;
              overrides = [ (byRegex ".* out" negative) ];
            })
            (timeseries {
              title = "Disk I/O by unit";
              targets = [
                (q ''sum by (unit) (rate(container_blkio_device_usage_total{${sel}, operation="Read"}[$__rate_interval]))'' "{{unit}} read")
                (q ''sum by (unit) (rate(container_blkio_device_usage_total{${sel}, operation="Write"}[$__rate_interval]))'' "{{unit}} write")
              ];
              unit = "Bps";
              min = null;
              overrides = [ (byRegex ".* write" negative) ];
            })
          ])

          (header "Storage")
          (
            if s.filesystem == null then
              let
                total =
                  location:
                  stat {
                    title = location;
                    targets = [
                      (q ''sum(service_disk_usage_bytes{${sel}, location="${location}"}) or vector(0)'' "")
                    ];
                    unit = "bytes";
                    graphMode = "area";
                    thresholds = steps "blue" [ ];
                  };
              in
              sized 7 [
                [
                  3
                  (stat {
                    title = "Total";
                    targets = [ (q "sum(service_disk_usage_bytes{${sel}}) or vector(0)" "") ];
                    unit = "bytes";
                    graphMode = "area";
                    thresholds = steps "blue" [ ];
                  })
                ]
                [
                  3
                  (total "VPS")
                ]
                [
                  3
                  (total "PostgreSQL")
                ]
                [
                  3
                  (total "Storage Box")
                ]
                [
                  6
                  (bargauge {
                    title = "Breakdown";
                    targets = [
                      (q "sum by (location, path) (service_disk_usage_bytes{${sel}})" "{{location}} : {{path}}")
                    ];
                    unit = "bytes";
                    thresholds = steps "blue" [ ];
                  })
                ]
                [
                  6
                  (timeseries {
                    title = "Over time";
                    targets = [ (q "sum by (location) (service_disk_usage_bytes{${sel}})" "{{location}}") ];
                    unit = "bytes";
                    stack = true;
                    fill = 40;
                  })
                ]
              ]
            else
              null
          )
          (
            if s.filesystem != null then
              let
                fs = ''mountpoint="${s.filesystem}"'';
                used = "node_filesystem_size_bytes{${fs}} - node_filesystem_avail_bytes{${fs}}";
              in
              sized 7 [
                [
                  4
                  (stat {
                    title = "Used";
                    targets = [ (q used "") ];
                    unit = "bytes";
                    graphMode = "area";
                    thresholds = steps "blue" [ ];
                  })
                ]
                [
                  4
                  (stat {
                    title = "Usage";
                    targets = [ (q "(${used}) / node_filesystem_size_bytes{${fs}}" "") ];
                    unit = "percentunit";
                    decimals = 1;
                    thresholds = usage;
                  })
                ]
                [
                  8
                  (bargauge {
                    title = "By service";
                    targets = [
                      (q ''sort_desc(sum by (service) (service_disk_usage_bytes{location="Storage Box"}))'' "{{service}}")
                    ];
                    unit = "bytes";
                    thresholds = steps "blue" [ ];
                  })
                ]
                [
                  8
                  (timeseries {
                    title = "Over time";
                    targets = [
                      (q used "Used")
                      (q "node_filesystem_size_bytes{${fs}}" "Total")
                    ];
                    unit = "bytes";
                    overrides = [ (byName "Total" (dashed // { color = fixed "red"; })) ];
                  })
                ]
              ]
            else
              null
          )

          (if hasProbes then header "Availability" else null)
          (
            if hasProbes then
              even 4 [
                (stat {
                  title = "Probes";
                  targets = [ (q "min(probe_success{${critical}})" "") ];
                  mappings = upDown;
                  colorMode = "background";
                  thresholds = upThresholds;
                })
                (stat {
                  title = "Latency";
                  targets = [ (q "max(probe_duration_seconds{${critical}})" "") ];
                  unit = "s";
                  graphMode = "area";
                  thresholds = latency;
                })
                (stat {
                  title = "HTTP status";
                  targets = [ (q "max(probe_http_status_code{${critical}})" "") ];
                  decimals = 0;
                  noValue = "-";
                  thresholds = steps "red" [
                    [
                      200
                      "green"
                    ]
                    [
                      400
                      "orange"
                    ]
                    [
                      500
                      "red"
                    ]
                  ];
                })
                (stat {
                  title = "Certificate";
                  targets = [ (q "min(probe_ssl_earliest_cert_expiry{${sel}}) - time()" "") ];
                  unit = "dtdurations";
                  decimals = 0;
                  noValue = "-";
                  thresholds = certificate;
                })
              ]
            else
              null
          )
          (
            if hasProbes then
              even 7 (
                [ (stateTimeline "Probes" [ (q "probe_success{${critical}}" "{{probe}}") ]) ]
                ++ lib.optional hasHttpProbes (timeseries {
                  title = "Latency by phase";
                  targets = [ (q "sum by (phase) (probe_http_duration_seconds{${critical}})" "{{phase}}") ];
                  unit = "s";
                  stack = true;
                  fill = 40;
                })
              )
            else
              null
          )

          (if hasHosts then header "HTTP (${lib.concatStringsSep ", " s.hosts})" else null)
          (
            if hasHosts then
              even 8 [
                (timeseries {
                  title = "Requests by status code";
                  targets = [
                    (q "sum by (code) (rate(caddy_http_request_duration_seconds_count{${sel}}[$__rate_interval]))" "{{code}}")
                  ];
                  unit = "reqps";
                  stack = true;
                  fill = 40;
                  overrides = [
                    (byRegex "2.." { color = fixed "green"; })
                    (byRegex "3.." { color = fixed "blue"; })
                    (byRegex "4.." { color = fixed "orange"; })
                    (byRegex "5.." { color = fixed "red"; })
                  ];
                })
                (timeseries {
                  title = "Response time";
                  targets = [
                    (q "histogram_quantile(0.5, sum by (le) (rate(caddy_http_request_duration_seconds_bucket{${sel}}[$__rate_interval])))" "p50")
                    (q "histogram_quantile(0.95, sum by (le) (rate(caddy_http_request_duration_seconds_bucket{${sel}}[$__rate_interval])))" "p95")
                  ];
                  unit = "s";
                })
                (timeseries {
                  title = "Traffic";
                  targets = [
                    (q "sum(rate(caddy_http_request_size_bytes_sum{${sel}}[$__rate_interval]))" "In")
                    (q "sum(rate(caddy_http_response_size_bytes_sum{${sel}}[$__rate_interval]))" "Out")
                  ];
                  unit = "Bps";
                  min = null;
                  overrides = [ (byName "Out" negative) ];
                })
              ]
            else
              null
          )

          (header "Logs")
          (even 6 [ (logVolume "Volume by level" stream) ])
          (even 18 [ (logs "Logs" stream) ])
        ];
    };

  serviceDashboard = serviceDashboardWith [ ];

  services = dashboard {
    uid = "services";
    title = "Services";
    tags = [ "vps" ];
    rows = [
      (even 18 [
        (table {
          title = "Overview";
          targets = [
            (qi (serviceUp ''service!=""''))
            (qi "avg_over_time((${serviceAvailable ''service!=""''})[$__range:1m])")
            (qi ''sum by (service, slug) (rate(container_cpu_usage_seconds_total{service!=""}[5m]))'')
            (qi ''sum by (service, slug) (container_memory_working_set_bytes{service!=""})'')
            (qi "sum by (service, slug) (${ipBytes "ingress" ''service!=""'' "5m"}) + sum by (service, slug) (${
              ipBytes "egress" ''service!=""'' "5m"
            })")
            (qi ''sum by (service, slug) (round(increase(systemd_service_restart_total{service!=""}[$__range])))'')
            (qi ''sum by (service, slug) (rate(caddy_http_request_duration_seconds_count{service!=""}[5m]))'')
            (qi ''max by (service, slug) (probe_duration_seconds{service!="", critical="true"})'')
            (qi ''sum by (service, slug) (service_disk_usage_bytes{service!=""})'')
            (qi ''sum by (service, slug) (service_disk_usage_bytes{service!="", location="Storage Box"}) or (0 * group by (service, slug) (systemd_unit_state{service!=""}))'')
          ];
          transformations = merged {
            service = "Service";
            "Value #A" = "Status";
            "Value #B" = "Availability";
            "Value #C" = "CPU";
            "Value #D" = "RAM";
            "Value #E" = "Network";
            "Value #F" = "Restarts";
            "Value #G" = "Requests";
            "Value #H" = "Latency";
            "Value #I" = "Disk";
            "Value #J" = "Storage Box";
          };
          sortBy = [
            {
              displayName = "Service";
              desc = false;
            }
          ];
          overrides = [
            (byName "Service" {
              links = [
                {
                  title = "Open dashboard";
                  url = "/d/service-\${__data.fields.slug}?\${__url_time_range}";
                }
              ];
            })
            (byName "Status" {
              mappings = upDown;
              "custom.cellOptions" = {
                type = "color-background";
                mode = "basic";
              };
              thresholds = {
                mode = "absolute";
                steps = upThresholds;
              };
            })
            (byName "Availability" (
              colored availability {
                unit = "percentunit";
                decimals = 2;
              }
            ))
            (byName "CPU" {
              unit = "percentunit";
              decimals = 1;
            })
            (byName "RAM" { unit = "bytes"; })
            (byName "Network" { unit = "Bps"; })
            (byName "Requests" { unit = "reqps"; })
            (byName "Latency" (colored latency { unit = "s"; }))
            (byName "Disk" { unit = "bytes"; })
            (byName "Storage Box" { unit = "bytes"; })
          ];
        })
      ])
      (even 12 [ (stateTimeline "History" [ (q (serviceUp ''service!=""'') "{{service}}") ]) ])
      (even 9 [
        (timeseries {
          title = "CPU by service";
          targets = [
            (q ''sum by (service) (rate(container_cpu_usage_seconds_total{service!=""}[$__rate_interval]))'' "{{service}}")
          ];
          unit = "percentunit";
          stack = true;
          fill = 40;
          legend = "table";
          calcs = [
            "mean"
            "max"
            "lastNotNull"
          ];
        })
        (timeseries {
          title = "RAM by service";
          targets = [
            (q ''sum by (service) (container_memory_working_set_bytes{service!=""})'' "{{service}}")
          ];
          unit = "bytes";
          stack = true;
          fill = 40;
          legend = "table";
          calcs = [
            "mean"
            "max"
            "lastNotNull"
          ];
        })
      ])
    ];
  };

  vps = dashboard {
    uid = "vps";
    title = "VPS";
    rows = [
      (even 4 [
        (stat {
          title = "Uptime";
          targets = [ (q "time() - node_boot_time_seconds" "") ];
          unit = "dtdurations";
          decimals = 0;
          thresholds = steps "blue" [ ];
        })
        (stat {
          title = "CPU";
          targets = [ (q ''1 - avg(rate(node_cpu_seconds_total{mode="idle"}[$__rate_interval]))'' "") ];
          unit = "percentunit";
          decimals = 1;
          graphMode = "area";
          thresholds = steps "green" [
            [
              0.7
              "orange"
            ]
            [
              0.9
              "red"
            ]
          ];
        })
        (stat {
          title = "RAM";
          targets = [ (q "1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes" "") ];
          unit = "percentunit";
          decimals = 1;
          graphMode = "area";
          thresholds = usage;
        })
        (stat {
          title = "Swap";
          targets = [ (q "1 - node_memory_SwapFree_bytes / node_memory_SwapTotal_bytes" "") ];
          unit = "percentunit";
          decimals = 1;
          graphMode = "area";
          thresholds = steps "green" [
            [
              0.5
              "orange"
            ]
            [
              0.8
              "red"
            ]
          ];
        })
        (stat {
          title = "Disk /";
          targets = [
            (q ''1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}'' "")
          ];
          unit = "percentunit";
          decimals = 1;
          thresholds = usage;
        })
        (stat {
          title = "Load 1m";
          targets = [ (q "node_load1" "") ];
          decimals = 2;
          graphMode = "area";
          thresholds = steps "green" [
            [
              4.5
              "orange"
            ]
            [
              6
              "red"
            ]
          ];
        })
        (stat {
          title = "Failed units";
          targets = [ (q ''count(systemd_unit_state{state="failed"} == 1) or vector(0)'' "") ];
          decimals = 0;
          colorMode = "background";
          thresholds = steps "green" [
            [
              1
              "red"
            ]
          ];
        })
        (stat {
          title = "Services down";
          targets = [ (q "count(${serviceUp ''service!=""''} == 0) or vector(0)" "") ];
          decimals = 0;
          colorMode = "background";
          thresholds = steps "green" [
            [
              1
              "red"
            ]
          ];
        })
      ])

      (even 8 [
        (timeseries {
          title = "CPU by mode";
          targets = [
            (q ''sum by (mode) (rate(node_cpu_seconds_total{mode!="idle"}[$__rate_interval])) / scalar(${cores})'' "{{mode}}")
          ];
          unit = "percentunit";
          stack = true;
          fill = 40;
          max = 1;
        })
        (timeseries {
          title = "Load average";
          targets = [
            (q "node_load1" "1m")
            (q "node_load5" "5m")
            (q "node_load15" "15m")
            (q cores "Cores")
          ];
          overrides = [ (byName "Cores" (dashed // { color = fixed "red"; })) ];
        })
      ])

      (even 8 [
        (timeseries {
          title = "Memory";
          targets = [
            (q "node_memory_MemTotal_bytes - node_memory_MemFree_bytes - node_memory_Buffers_bytes - node_memory_Cached_bytes - node_memory_SReclaimable_bytes" "Used")
            (q "node_memory_Buffers_bytes + node_memory_Cached_bytes + node_memory_SReclaimable_bytes" "Cache")
            (q "node_memory_MemFree_bytes" "Free")
          ];
          unit = "bytes";
          stack = true;
          fill = 40;
          overrides = [
            (byName "Used" { color = fixed "orange"; })
            (byName "Cache" { color = fixed "blue"; })
            (byName "Free" { color = fixed "green"; })
          ];
        })
        (timeseries {
          title = "Swap";
          targets = [
            (q "node_memory_SwapTotal_bytes - node_memory_SwapFree_bytes" "Used")
            (q "node_memory_SwapTotal_bytes" "Total")
          ];
          unit = "bytes";
          overrides = [ (byName "Total" (dashed // { color = fixed "red"; })) ];
        })
        (timeseries {
          title = "Pressure (PSI)";
          targets = [
            (q "rate(node_pressure_cpu_waiting_seconds_total[$__rate_interval])" "CPU")
            (q "rate(node_pressure_memory_waiting_seconds_total[$__rate_interval])" "Memory")
            (q "rate(node_pressure_io_waiting_seconds_total[$__rate_interval])" "IO")
          ];
          unit = "percentunit";
        })
      ])

      (even 8 [
        (timeseries {
          title = "Network";
          targets = [
            (q ''sum by (device) (rate(node_network_receive_bytes_total{device!="lo"}[$__rate_interval]))'' "{{device}} in")
            (q ''sum by (device) (rate(node_network_transmit_bytes_total{device!="lo"}[$__rate_interval]))'' "{{device}} out")
          ];
          unit = "Bps";
          min = null;
          overrides = [ (byRegex ".* out" negative) ];
        })
        (timeseries {
          title = "Disk I/O";
          targets = [
            (q ''sum by (device) (rate(node_disk_read_bytes_total{device!~"zram.*|sr.*"}[$__rate_interval]))'' "{{device}} read")
            (q ''sum by (device) (rate(node_disk_written_bytes_total{device!~"zram.*|sr.*"}[$__rate_interval]))'' "{{device}} write")
          ];
          unit = "Bps";
          min = null;
          overrides = [ (byRegex ".* write" negative) ];
        })
      ])

      (even 8 [
        (table {
          title = "Filesystems";
          targets = [
            (qi (filesystems (m: "node_filesystem_size_bytes{${m}} - node_filesystem_avail_bytes{${m}}")))
            (qi (filesystems (m: "node_filesystem_size_bytes{${m}}")))
            (qi (filesystems (m: "1 - node_filesystem_avail_bytes{${m}} / node_filesystem_size_bytes{${m}}")))
          ];
          transformations = merged {
            fs = "Filesystem";
            "Value #A" = "Used";
            "Value #B" = "Total";
            "Value #C" = "Usage";
          };
          overrides = [
            (byName "Used" { unit = "bytes"; })
            (byName "Total" { unit = "bytes"; })
            (byName "Usage" {
              unit = "percentunit";
              decimals = 1;
              min = 0;
              max = 1;
              "custom.cellOptions" = {
                type = "gauge";
                mode = "gradient";
              };
              thresholds = {
                mode = "absolute";
                steps = usage;
              };
            })
          ];
        })
        (bargauge {
          title = "Disk by service";
          targets = [ (q "sort_desc(sum by (service) (service_disk_usage_bytes))" "{{service}}") ];
          unit = "bytes";
          thresholds = steps "blue" [ ];
        })
        (table {
          title = "Failed systemd units";
          targets = [ (qi ''systemd_unit_state{state="failed"} == 1'') ];
          transformations = [
            {
              id = "filterFieldsByName";
              options.include.names = [
                "name"
                "service"
              ];
            }
          ];
        })
      ])

      (header "Services")
      (even 9 [
        (timeseries {
          title = "CPU by service";
          targets = [
            (q ''sum by (service) (rate(container_cpu_usage_seconds_total{service!=""}[$__rate_interval]))'' "{{service}}")
          ];
          unit = "percentunit";
          stack = true;
          fill = 40;
          legend = "table";
          calcs = [
            "mean"
            "max"
            "lastNotNull"
          ];
        })
        (timeseries {
          title = "RAM by service";
          targets = [
            (q ''sum by (service) (container_memory_working_set_bytes{service!=""})'' "{{service}}")
          ];
          unit = "bytes";
          stack = true;
          fill = 40;
          legend = "table";
          calcs = [
            "mean"
            "max"
            "lastNotNull"
          ];
        })
      ])
      (even 12 [
        (table {
          title = "Resources by systemd unit";
          targets = [
            (qi "sum by (unit) (rate(container_cpu_usage_seconds_total[5m]))")
            (qi "sum by (unit) (container_memory_working_set_bytes)")
            (qi ''sum by (unit) (rate(container_blkio_device_usage_total{operation="Read"}[5m]))'')
            (qi ''sum by (unit) (rate(container_blkio_device_usage_total{operation="Write"}[5m]))'')
          ];
          transformations = merged {
            unit = "Unit";
            "Value #A" = "CPU";
            "Value #B" = "RAM";
            "Value #C" = "Read";
            "Value #D" = "Write";
          };
          sortBy = [
            {
              displayName = "RAM";
              desc = true;
            }
          ];
          overrides = [
            (byName "CPU" {
              unit = "percentunit";
              decimals = 1;
            })
            (byName "RAM" { unit = "bytes"; })
            (byName "Read" { unit = "Bps"; })
            (byName "Write" { unit = "Bps"; })
          ];
        })
      ])
    ];
  };

  logsDashboard = dashboard {
    uid = "logs";
    title = "Logs";
    time = "now-1h";
    variables = [
      {
        type = "query";
        name = "unit";
        label = "Unit";
        datasource = vl;
        query = {
          refId = "A";
          type = "fieldValue";
          field = "_SYSTEMD_UNIT";
          query = "*";
          limit = 500;
        };
        refresh = 2;
        sort = 1;
        multi = true;
        includeAll = true;
        current = {
          text = [ "All" ];
          value = [ "$__all" ];
        };
        options = [ ];
        regex = "";
      }
      (textbox "search" "Search" "*")
    ];
    rows =
      let
        stream = "{_SYSTEMD_UNIT=$unit} $search";
      in
      [
        (even 7 [ (logVolume "Volume by level" stream) ])
        (even 8 [
          (timeseries {
            title = "Volume by unit";
            ds = vl;
            targets = [ (lq "${stream} | stats by (_SYSTEMD_UNIT) count() logs" "{{_SYSTEMD_UNIT}}") ];
            drawStyle = "bars";
            stack = true;
            fill = 80;
          })
          (timeseries {
            title = "Errors by unit";
            ds = vl;
            targets = [
              (lq ''${stream} level:in("emerg", "alert", "crit", "critical", "err", "error") | stats by (_SYSTEMD_UNIT) count() logs'' "{{_SYSTEMD_UNIT}}")
            ];
            drawStyle = "bars";
            stack = true;
            fill = 80;
          })
        ])
        (even 22 [ (logs "Logs" stream) ])
      ];
  };

  status =
    let
      onlineMappings = stateMappings "Online" "Degraded" "Offline";

      shown = lib.filter (s: s.status) catalog;

      names = ''service=~"${lib.concatMapStringsSep "|" (s: lib.escapeRegex s.name) shown}"'';

      all = serviceUp names;

      uptime =
        sel: label: window:
        stat {
          title = "";
          targets = [ (q "avg_over_time((${serviceAvailable sel})[${window}:5m])" label) ];
          unit = "percentunit";
          decimals = 2;
          thresholds = availability;
          textMode = "value_and_name";
        };

      responseTime =
        sel:
        stat {
          title = "";
          targets = [ (q ''max(probe_duration_seconds{${sel}, critical="true"})'' "Response time") ];
          unit = "s";
          thresholds = latency;
          graphMode = "area";
          textMode = "value_and_name";
          noValue = "-";
          calcs = [ "mean" ];
        };

      line =
        s:
        let
          sel = ''service="${s.name}"'';
        in
        sized 3 [
          [
            5
            (stat {
              title = "";
              targets = [ (q (serviceUp sel) s.name) ];
              mappings = onlineMappings;
              colorMode = "background";
              thresholds = upThresholds;
              textMode = "value_and_name";
            })
          ]
          [
            2
            (uptime sel "24 h" "1d")
          ]
          [
            2
            (uptime sel "7 days" "7d")
          ]
          [
            2
            (uptime sel "30 days" "30d")
          ]
          [
            3
            (responseTime sel)
          ]
          [
            10
            (stateTimeline "" [ (q (serviceUp sel) " ") ])
          ]
        ];
    in
    dashboard {
      uid = "status";
      title = "Status";
      tags = [ "vps" ];
      time = "now-24h";
      links = [ ];
      rows = [
        (sized 4 [
          [
            4
            (stat {
              title = "Services online";
              targets = [ (q "count(${all} == 1) or vector(0)" "") ];
              decimals = 0;
              thresholds = steps "green" [ ];
            })
          ]
          [
            4
            (stat {
              title = "Services degraded";
              targets = [ (q "count(${all} > 0 < 1) or vector(0)" "") ];
              decimals = 0;
              colorMode = "background";
              thresholds = steps "green" [
                [
                  1
                  "orange"
                ]
              ];
            })
          ]
          [
            4
            (stat {
              title = "Services offline";
              targets = [ (q "count(${all} == 0) or vector(0)" "") ];
              decimals = 0;
              colorMode = "background";
              thresholds = steps "green" [
                [
                  1
                  "red"
                ]
              ];
            })
          ]
          [
            6
            (stat {
              title = "Average availability (30 days)";
              targets = [ (q "avg(avg_over_time((${serviceAvailable names})[30d:5m]))" "") ];
              unit = "percentunit";
              decimals = 2;
              thresholds = availability;
            })
          ]
          [
            6
            (stat {
              title = "Average response time";
              targets = [ (q ''avg(max by (service) (probe_duration_seconds{${names}, critical="true"}))'' "") ];
              unit = "s";
              thresholds = latency;
              graphMode = "area";
              calcs = [ "mean" ];
            })
          ]
        ])
        (header "Services")
      ]
      ++ map line shown;
    };
in
{
  provisioned = {
    inherit vps services status;
    logs = logsDashboard;
  }
  // lib.listToAttrs (map (s: lib.nameValuePair "service-${s.slug}" (serviceDashboard s)) catalog);

  kalnu =
    serviceDashboardWith [
      (header "Alerts")
      (sized 6 [
        [
          24
          {
            type = "alertlist";
            title = "Active alerts";
            options = {
              viewMode = "list";
              groupMode = "default";
              groupBy = [ ];
              maxItems = 50;
              sortOrder = 1;
              dashboardAlerts = false;
              alertName = "";
              alertInstanceLabelFilter = "";
              datasource = "";
              folder = null;
              showInstances = true;
              stateFilter = {
                firing = true;
                pending = true;
                noData = true;
                normal = false;
                error = true;
              };
            };
          }
        ]
      ])
    ] (lib.findFirst (s: s.slug == "kalnu") null catalog)
    // {
      links = [ ];
    };
}
