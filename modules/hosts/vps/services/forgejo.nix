{ ... }:
{

  flake.nixosModules.vpsForgejo =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      domain = "forge.pixilie.net";
      admin = "kristen";
      githubUser = "pixilie";
      tangledHandle = "pixilie.net";
      tangledDid = "did:plc:uwpegu45kwouaymymzu4nwou";
      cfg = config.services.forgejo;
      api = "http://${cfg.settings.server.HTTP_ADDR}:${toString cfg.settings.server.HTTP_PORT}/api/v1";

      sync = pkgs.writeShellApplication {
        name = "forgejo-mirror-sync";
        runtimeInputs = with pkgs; [
          curl
          jq
          coreutils
        ];
        text = ''
          admin_password=$(cat "$CREDENTIALS_DIRECTORY/admin_password")
          github_token=$(cat "$CREDENTIALS_DIRECTORY/github_token")
          case "$github_token" in
            github_pat_* | ghp_*) ;;
            *) github_token="" ;;
          esac

          forgejo() {
            local method=$1 path=$2
            shift 2
            curl -sS --fail-with-body -u "${admin}:$admin_password" \
              -H "Content-Type: application/json" -X "$method" "${api}$path" "$@"
          }

          exists() {
            curl -s -o /dev/null -w '%{http_code}' -u "${admin}:$admin_password" "${api}$1" | grep -qx 200
          }

          for _ in $(seq 60); do
            exists /version && break
            sleep 2
          done

          for org in tangled github; do
            exists "/orgs/$org" || forgejo POST /orgs \
              -d "$(jq -nc --arg o "$org" '{username: $o, visibility: "private"}')" > /dev/null
          done

          if [ -n "$github_token" ]; then
            github_repos=$(curl -sS --fail -H "Authorization: Bearer $github_token" \
              "https://api.github.com/user/repos?affiliation=owner&per_page=100")
          else
            github_repos=$(curl -sS --fail "https://api.github.com/users/${githubUser}/repos?per_page=100")
          fi
          github_repos=$(jq -c '[.[] | select(.fork | not) | {name, private, clone_url}]' <<< "$github_repos")

          pds=$(curl -sS --fail "https://plc.directory/${tangledDid}" \
            | jq -r '.service[] | select(.id == "#atproto_pds") | .serviceEndpoint')
          tangled_repos=$(curl -sS --fail \
            "$pds/xrpc/com.atproto.repo.listRecords?repo=${tangledDid}&collection=org.tangled.repo.declaration&limit=100" \
            | jq -r '.records[].uri | split("/") | last')

          for name in $tangled_repos; do
            if ! exists "/repos/tangled/$name"; then
              echo "tangled/$name: creating pull mirror"
              forgejo POST /repos/migrate -d "$(jq -nc --arg n "$name" '{
                clone_addr: "https://tangled.org/${tangledHandle}/\($n)",
                repo_owner: "tangled", repo_name: $n,
                service: "git", mirror: true, mirror_interval: "10m", private: false
              }')" > /dev/null
            fi

            [ -n "$github_token" ] || continue
            target=$(jq -r --arg n "$name" 'map(select((.name | ascii_downcase) == ($n | ascii_downcase))) | first | .clone_url // empty' <<< "$github_repos")
            if [ -z "$target" ]; then
              echo "$name: creating github.com/${githubUser}/$name"
              target=$(curl -sS --fail-with-body -X POST -H "Authorization: Bearer $github_token" \
                https://api.github.com/user/repos \
                -d "$(jq -nc --arg n "$name" '{name: $n, private: false, auto_init: false}')" \
                | jq -r .clone_url)
            fi
            if [ "$(forgejo GET "/repos/tangled/$name/push_mirrors" | jq length)" = 0 ]; then
              echo "tangled/$name: creating push mirror to $target"
              forgejo POST "/repos/tangled/$name/push_mirrors" -d "$(jq -nc --arg t "$target" --arg p "$github_token" '{
                remote_address: $t, remote_username: "x-access-token", remote_password: $p,
                interval: "1h", sync_on_commit: true
              }')" > /dev/null
            fi
          done

          tangled_lower=$(tr '[:upper:]' '[:lower:]' <<< "$tangled_repos")
          jq -c '.[]' <<< "$github_repos" | while read -r repo; do
            name=$(jq -r .name <<< "$repo")
            grep -qxF "$(tr '[:upper:]' '[:lower:]' <<< "$name")" <<< "$tangled_lower" && continue
            exists "/repos/github/$name" && continue
            echo "github/$name: creating pull mirror"
            forgejo POST /repos/migrate -d "$(jq -nc --argjson r "$repo" --arg p "$github_token" '{
              clone_addr: $r.clone_url, repo_owner: "github", repo_name: $r.name,
              service: "git", mirror: true, mirror_interval: "1h", private: $r.private
            } + (if $p == "" then {} else {auth_username: "x-access-token", auth_password: $p} end)')" > /dev/null
          done
        '';
      };
    in
    {
      sops.secrets = {
        forgejo_admin_password.owner = cfg.user;
        forgejo_github_token = { };
      };

      sops.templates."forgejo-smtp-password" = {
        owner = cfg.user;
        restartUnits = [ "forgejo.service" ];
        content = config.sops.placeholder.maddy_noreply_password;
      };

      services.forgejo = {
        enable = true;
        database.type = "sqlite3";
        lfs.enable = false;
        secrets.mailer.PASSWD = config.sops.templates."forgejo-smtp-password".path;
        settings = {
          DEFAULT.APP_NAME = "pixilie mirrors";
          server = {
            DOMAIN = domain;
            ROOT_URL = "https://${domain}/";
            HTTP_ADDR = "127.0.0.1";
            HTTP_PORT = 3300;
            DISABLE_SSH = true;
            OFFLINE_MODE = true;
            LANDING_PAGE = "explore";
          };
          service = {
            DISABLE_REGISTRATION = true;
            SHOW_REGISTRATION_BUTTON = false;
            REQUIRE_SIGNIN_VIEW = true;
            ENABLE_NOTIFY_MAIL = false;
          };
          "service.explore".DISABLE_USERS_PAGE = true;
          openid = {
            ENABLE_OPENID_SIGNIN = false;
            ENABLE_OPENID_SIGNUP = false;
          };
          oauth2.ENABLED = false;
          repository = {
            DEFAULT_REPO_UNITS = "repo.code";
            DISABLED_REPO_UNITS = lib.concatStringsSep "," [
              "repo.issues"
              "repo.ext_issues"
              "repo.pulls"
              "repo.wiki"
              "repo.ext_wiki"
              "repo.projects"
              "repo.packages"
              "repo.actions"
              "repo.releases"
            ];
            DISABLE_STARS = true;
            DISABLE_FORKS = true;
          };
          mirror = {
            ENABLED = true;
            MIN_INTERVAL = "10m";
            DEFAULT_INTERVAL = "1h";
          };
          migrations = {
            ALLOWED_DOMAINS = "github.com,tangled.org,knot.pixilie.net";
            ALLOW_LOCALNETWORKS = false;
          };
          packages.ENABLED = false;
          actions.ENABLED = false;
          federation.ENABLED = false;
          mailer = {
            ENABLED = true;
            PROTOCOL = "smtp";
            SMTP_ADDR = "127.0.0.1";
            SMTP_PORT = 587;
            USER = "noreply@pixilie.net";
            FROM = "\"pixilie forge\" <noreply@pixilie.net>";
          };
          "cron.update_checker".ENABLED = false;
          session.COOKIE_SECURE = true;
          log.LEVEL = "Warn";
        };
      };

      systemd.services.forgejo.preStart = lib.mkAfter ''
        if ! ${lib.getExe cfg.package} admin user list --admin | grep -qw ${admin}; then
          ${lib.getExe cfg.package} admin user create --admin --username ${admin} \
            --email kristen@pixilie.net --must-change-password=false \
            --password "$(cat ${config.sops.secrets.forgejo_admin_password.path})"
        fi
      '';

      systemd.services.forgejo-mirror-sync = {
        description = "Create Forgejo mirrors for Tangled and GitHub repositories";
        after = [
          "forgejo.service"
          "network-online.target"
        ];
        requires = [ "forgejo.service" ];
        wants = [ "network-online.target" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe sync;
          DynamicUser = true;
          LoadCredential = [
            "admin_password:${config.sops.secrets.forgejo_admin_password.path}"
            "github_token:${config.sops.secrets.forgejo_github_token.path}"
          ];
        };
      };

      systemd.timers.forgejo-mirror-sync = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5m";
          OnUnitActiveSec = "1h";
        };
      };

      services.caddy.virtualHosts.${domain}.extraConfig = ''
        encode zstd gzip
        reverse_proxy ${cfg.settings.server.HTTP_ADDR}:${toString cfg.settings.server.HTTP_PORT}
      '';
    };
}
