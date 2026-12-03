# Canonical profile module for the directo store stack.
#
# Consumed as `inputs.directo.nixosModules.default`; the flake applies this
# file to its own `self` so packages and secret paths default correctly:
#
#   services.directo.profile = {
#     enable = true;
#     mode = "production";                 # or "development"
#     serverName = "store.directo-qro.com";
#     ports = { nginx = 80; backend = 3002; };
#   };
#
# Production mode declares its own agenix secrets (files under
# ${self}/secrets/*.age, mode 0400) — the consumer must import
# agenix.nixosModules.default. Development mode adds a local hosts alias and
# postgres trust auth for the directo user.
#
# Postgres-sharing invariant: every project on the same host MUST agree on
# `ports.database` (NixOS cannot merge a single-valued port across modules).
#
# The packages default to the Bend halves (the flake's directo-backend-bundle:
# the backend and directo-migrate in Bend; its website: the bend-frp pages).
# The Haskell ones stay buildable, and run the same here:
#
#   services.directo.profile.packages = {
#     backend    = inputs.directo.packages.${system}.directo-backend-bundle-haskell;
#     staticRoot = inputs.directo.packages.${system}.website-reflex;
#   };
#
# The Bend programs run psql for each query (the server's own psql, by
# DIRECTO_PSQL) and curl for HTTPS; a password in DATABASE_URL goes to a
# passfile in the service's runtime directory (PGPASSFILE), not to psql's
# command line. The Haskell programs ignore both settings.

self:
{ config, lib, pkgs, options, ... }:

let
  cfg = config.services.directo.profile;

  production  = cfg.mode == "production";
  development = cfg.mode == "development";

  selfPackages = self.packages.${pkgs.stdenv.hostPlatform.system};

  # What the Bend programs are told (the Haskell ones ignore it): the psql
  # of the server they talk to, and where DATABASE_URL's password goes (a
  # file in the unit's own runtime directory, 0700, gone when it stops)
  bendEnv = unit: {
    DIRECTO_PSQL = "${config.services.postgresql.package}/bin/psql";
    PGPASSFILE   = "/run/${unit}/pgpass";
  };
  bendRuntime = unit: {
    RuntimeDirectory     = unit;
    RuntimeDirectoryMode = "0700";
  };

  devDatabaseUrl =
    "postgres://${cfg.database.user}@localhost:${toString cfg.ports.database}/${cfg.database.name}";

  publicBaseUrl =
    "${if production then "https" else "http"}://${cfg.serverName}"
    + lib.optionalString (development && cfg.ports.nginx != 80)
        ":${toString cfg.ports.nginx}";

  # An explicit override wins; otherwise the in-repo agenix secret is declared and used.
  secretPath = override: name:
    if override != null then override else config.age.secrets.${name}.path;
  declare = override: name: owner: lib.optionalAttrs (override == null) {
    ${name} = { file = self + "/secrets/${name}.age"; inherit owner; group = owner; mode = "0400"; };
  };

  dbPasswordFile = secretPath cfg.secrets.dbPasswordFile        "directo-db-password";
  backendEnvFile = secretPath cfg.secrets.backendEnvFile        "directo-backend-env";
  adminHashFile  = secretPath cfg.secrets.adminPasswordHashFile "directo-admin-password-hash";

  secretDecls =
       declare cfg.secrets.dbPasswordFile        "directo-db-password"         "postgres"
    // declare cfg.secrets.backendEnvFile        "directo-backend-env"         "root"
    // declare cfg.secrets.adminPasswordHashFile "directo-admin-password-hash" "root";

  # Two instances (ports.backendB): directo-roll deploys, the switch
  # restarts neither
  rolling = cfg.ports.backendB != null;

  # An instance of the backend: the unit `name`, listening on `port`
  backendService = name: port: {
    description = "directo backend" + lib.optionalString (name != "directo-backend") " (${name})";
    after       = [ "postgresql.service" "postgresql-setup.service" "directo-migrate.service" ];
    requires    = [ "postgresql.service" "postgresql-setup.service" "directo-migrate.service" ];

    environment = {
      DIRECTO_PORT            = toString port;
      DIRECTO_PUBLIC_BASE_URL = publicBaseUrl;
    } // bendEnv name // lib.optionalAttrs production {
      DIRECTO_COOKIE_SECURE = "1";
      # The backend runs as DynamicUser and cannot read a 0400 root-owned
      # secret directly; systemd hands it a private copy.
      DIRECTO_ADMIN_PASSWORD_HASH_FILE = "/run/credentials/${name}.service/admin-hash";
    } // lib.optionalAttrs development {
      DATABASE_URL = devDatabaseUrl;
    };

    serviceConfig = {
      ExecStart      = "${cfg.packages.backend}/bin/directo-backend";
      Restart        = "on-failure";
      DynamicUser    = true;
      # Blast-radius containment on shared hosts (e.g. xty with 0 swap and
      # co-located apps): each Bend instance uses ~4 MB RSS in steady state,
      # so 256M/128 tasks gives wide headroom while protecting postgresql and
      # sibling services from runaway memory or psql fork storms.
      MemoryMax      = cfg.limits.memoryMax;
      TasksMax       = cfg.limits.tasksMax;
      OOMScoreAdjust = 200;
    } // bendRuntime name // lib.optionalAttrs (production || cfg.secrets.backendEnvFile != null) {
      # In development an explicit backendEnvFile can supply optional
      # credentials (Mercado Pago token, Google OAuth client id/secret).
      EnvironmentFile = [ backendEnvFile ];
    } // lib.optionalAttrs production (hardening // {
      LoadCredential = [ "admin-hash:${adminHashFile}" ];
    });
  } // lib.optionalAttrs rolling {
    # directo-roll restarts it, after the gate and the migrations
    restartIfChanged = false;
  };

  # What directo-roll compares an instance's last roll with: its unit file
  unitToken = name: "${config.systemd.units."${name}.service".unit}";

  hardening = {
    NoNewPrivileges = true;
    PrivateTmp = true;
    PrivateDevices = true;
    ProtectSystem = "strict";
    ProtectHome = true;
    ProtectControlGroups = true;
    ProtectKernelTunables = true;
    ProtectKernelModules = true;
    LockPersonality = true;
    RestrictSUIDSGID = true;
    RestrictRealtime = true;
    SystemCallArchitectures = "native";
    UMask = "0077";
  };
in {
  options.services.directo.profile = {
    enable = lib.mkEnableOption "directo store stack profile";

    mode = lib.mkOption {
      type = lib.types.enum [ "development" "production" ];
      description = "Deployment mode used to select secure defaults.";
    };

    serverName = lib.mkOption {
      type = lib.types.str;
      description = "Public DNS name (vhost) served by nginx.";
    };

    ports = {
      nginx = lib.mkOption {
        type = lib.types.port;
        description = "Public HTTP port for nginx.";
      };

      backend = lib.mkOption {
        type = lib.types.port;
        description = "Port the directo backend listens on.";
      };

      backendB = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = ''
          A second instance of the backend, on this port. With it, nginx
          sends /api/ to both instances (a request one refuses goes to the
          other), a switch restarts neither, and directo-roll (server/Roll.bend)
          deploys: the migrations gate, the migrations, then each instance in
          turn, the other one serving (server/DEPLOY.bend's laws). Without it,
          one instance, which the switch restarts.
        '';
      };

      database = lib.mkOption {
        type = lib.types.port;
        default = 5432;
        description = "PostgreSQL port (must match other co-located projects).";
      };
    };

    database = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "directo";
        description = "Database name.";
      };

      user = lib.mkOption {
        type = lib.types.str;
        default = cfg.database.name;
        description = "PostgreSQL user (defaults to the database name).";
      };
    };

    acmeEmail = lib.mkOption {
      type = lib.types.str;
      default = "hhefesto@rdataa.com";
      description = "Email used for ACME registration in production mode.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open the nginx port (and 443 in production) in the firewall.";
    };

    limits = {
      memoryMax = lib.mkOption {
        type = lib.types.str;
        default = "256M";
        description = "Per-instance systemd MemoryMax cap for directo backend units.";
      };

      tasksMax = lib.mkOption {
        type = lib.types.ints.positive;
        default = 128;
        description = "Per-instance systemd TasksMax cap (bounds concurrent psql subprocesses).";
      };
    };

    packages = {
      backend = lib.mkOption {
        type = lib.types.package;
        default = selfPackages.directo-backend-bundle;
        description = "The directo backend bundle (bin/directo-backend, bin/directo-migrate, share/directo/migrations): the Bend one by default; directo-backend-bundle-haskell is the Servant one.";
      };

      roll = lib.mkOption {
        type = lib.types.package;
        default = selfPackages.directo-roll;
        description = "directo-roll (server/Roll.bend), which deploys the two instances one at a time (ports.backendB).";
      };

      staticRoot = lib.mkOption {
        type = lib.types.package;
        default = selfPackages.website;
        description = "Static website bundle (client at /, admin at /admin/): the bend-frp pages by default; website-reflex is the Reflex-DOM one.";
      };
    };

    secrets = {
      dbPasswordFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Override for the PostgreSQL password file (production defaults to the in-repo agenix secret).";
      };

      backendEnvFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Override for the backend EnvironmentFile (DATABASE_URL, MERCADOPAGO_ACCESS_TOKEN, MERCADOPAGO_WEBHOOK_SECRET, STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, DIRECTO_GOOGLE_CLIENT_ID/SECRET).";
      };

      adminPasswordHashFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Override for the bcrypt admin password hash file.";
      };
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # ── postgres ──
      services.postgresql = {
        enable = true;
        settings.port = cfg.ports.database;
        ensureDatabases = [ cfg.database.name ];
        ensureUsers = [
          {
            name = cfg.database.user;
            ensureDBOwnership = true;
          }
        ];
      };

      # ── migrations ──
      systemd.services.directo-migrate = {
        description = "directo schema migrations";
        wantedBy    = [ "multi-user.target" ];
        before      = [ "directo-backend.service" ];
        after       = [ "postgresql.service" "postgresql-setup.service" ];
        requires    = [ "postgresql.service" "postgresql-setup.service" ];

        environment = {
          MIGRATIONS_DIR = "${cfg.packages.backend}/share/directo/migrations";
        } // bendEnv "directo-migrate" // lib.optionalAttrs development {
          DATABASE_URL = devDatabaseUrl;
        };

        serviceConfig = {
          Type            = "oneshot";
          RemainAfterExit = true;
          ExecStart       = "${cfg.packages.backend}/bin/directo-migrate";
          DynamicUser     = true;
        } // bendRuntime "directo-migrate" // lib.optionalAttrs production {
          EnvironmentFile = [ backendEnvFile ];
        };
      };

      # ── backend ──
      systemd.services.directo-backend = backendService "directo-backend" cfg.ports.backend // {
        wantedBy = [ "multi-user.target" ];
      };

      # ── nginx ──
      services.nginx = {
        enable = true;
        # Isolated rate-limit zones referenced only by directo's vhost:
        # protects /api/ from bursts (and shared Postgres max_connections) and
        # /api/admin/login from brute force without affecting sibling vhosts.
        appendHttpConfig = lib.mkIf production ''
          limit_req_zone $binary_remote_addr zone=directo_api:10m rate=50r/s;
          limit_req_zone $binary_remote_addr zone=directo_login:10m rate=5r/m;
        '';
        virtualHosts.${cfg.serverName} = let
          # Static files in the Nix store have mtime 1970-01-01; disabling
          # ETag / If-Modified-Since prevents stale 304 responses after deploy.
          securityHeaders = ''
            add_header X-Content-Type-Options nosniff always;
            add_header X-Frame-Options DENY always;
            add_header Referrer-Policy strict-origin-when-cross-origin always;
          '' + lib.optionalString production ''
            add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
          '';
          apiProxyExtra = lib.optionalString rolling ''
            proxy_next_upstream error timeout http_502 http_503 http_504;
            proxy_next_upstream_tries 2;
            proxy_connect_timeout 2s;
          '';
        in {
          listen = [
            { addr = "0.0.0.0"; port = cfg.ports.nginx; }
            { addr = "[::]";    port = cfg.ports.nginx; }
          ] ++ lib.optionals production [
            { addr = "0.0.0.0"; port = 443; ssl = true; }
            { addr = "[::]";    port = 443; ssl = true; }
          ];
          root = cfg.packages.staticRoot;
          extraConfig = ''
            etag off;
            if_modified_since off;
          '' + securityHeaders;
          locations."/" = {
            tryFiles = "$uri $uri/ /index.html";
            extraConfig = "expires 5m;";
          };
          locations."= /" = {
            tryFiles = "/index.html =404";
            extraConfig = "expires -1;";
          };
          locations."= /index.html" = {
            extraConfig = "expires -1;";
          };
          locations."= /admin" = {
            return = "302 /admin/";
          };
          locations."/admin/" = {
            alias = "${cfg.packages.staticRoot}/admin/";
            tryFiles = "$uri $uri/ /admin/index.html";
            extraConfig = "expires -1;";
          };
          locations."= /api/admin/login" = {
            proxyPass = if rolling
              then "http://directo_backend"
              else "http://127.0.0.1:${toString cfg.ports.backend}";
            recommendedProxySettings = true;
            extraConfig = apiProxyExtra + lib.optionalString production ''
              limit_req zone=directo_login burst=10 nodelay;
              limit_req_status 429;
            '';
          };
          locations."/api/" = {
            proxyPass = if rolling
              then "http://directo_backend"
              else "http://127.0.0.1:${toString cfg.ports.backend}";
            recommendedProxySettings = true;
            # an instance that refuses (restarting) passes the request on to
            # the other; a request it took and then dropped is passed on only
            # when it is idempotent (nginx never resends a POST it sent)
            extraConfig = apiProxyExtra + lib.optionalString production ''
              limit_req zone=directo_api burst=100 nodelay;
              limit_req_status 429;
            '';
          };
        };
        # max_fails = 0: nginx never marks an instance down for a refusal (by
        # default one refusal does, for 10 s): a refusal passes the request
        # to the other at once, and an instance back up gets requests again
        # at once. With the default, the rehearsal saw 38 requests of 101 get
        # 502 ("no live upstreams"): B, refused while it restarted, was still
        # marked down when A restarted.
        upstreams = lib.mkIf rolling {
          directo_backend.servers = {
            "127.0.0.1:${toString cfg.ports.backend}"  = { max_fails = 0; };
            "127.0.0.1:${toString cfg.ports.backendB}" = { max_fails = 0; };
          };
        };
      };

      networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall
        ([ cfg.ports.nginx ] ++ lib.optional production 443);
    }

    # ── two instances, deployed by directo-roll ──
    (lib.mkIf rolling {
      assertions = [
        {
          assertion = cfg.ports.backendB != cfg.ports.backend;
          message = "services.directo.profile.ports.backendB must differ from ports.backend.";
        }
      ];

      # Without nginx's reload, a switch that changes its configuration (a
      # vhost anywhere on the host) restarts nginx: every site is down for that
      # moment. The rehearsal of the first deploy saw it: 11 requests of 125
      # unanswered, nginx restarted for the new upstream.
      warnings = lib.optional (!config.services.nginx.enableReload)
        "services.directo.profile.ports.backendB: services.nginx.enableReload is off, so a switch that changes nginx's configuration restarts nginx, and every site on the host is down for that moment; set it to true for deploys without downtime (turning it on restarts nginx once).";

      # the second instance: started (and restarted) by directo-roll only, so
      # that it never runs before the gate and the migrations
      systemd.services.directo-backend-b = backendService "directo-backend-b" cfg.ports.backendB;

      # the switch leaves the migrations to directo-roll too (a restart of
      # directo-migrate would restart directo-backend with it: Requires=)
      systemd.services.directo-migrate.restartIfChanged = false;

      # A switch that changes either instance changes this unit, and so
      # restarts it: the deploy (server/Roll.bend). At boot it rolls the
      # instances once, one at a time, the site not up yet.
      systemd.services.directo-roll = {
        description = "directo: the deploy (the migrations gate, the migrations, each instance in turn)";
        wantedBy = [ "multi-user.target" ];
        # after nginx-config-reload too: a switch that turns the two instances
        # on also changes nginx's configuration, and nginx must have reloaded
        # (new workers, which pass a refused request to the other instance)
        # before an instance restarts: an old worker knows one instance only
        # (rehearsal-first, 2026-11-27: the roll ran while nginx reloaded,
        # and one request of 126 got 502). The old workers finish the
        # requests they hold; a request they took just before may still meet
        # a restart, which this ordering makes unlikely, not impossible.
        after    = [ "postgresql.service" "postgresql-setup.service" "directo-migrate.service" "directo-backend.service" "nginx.service" "nginx-config-reload.service" ];
        wants    = [ "directo-backend.service" ];
        path     = [ config.systemd.package pkgs.curl pkgs.coreutils ];

        environment = {
          MIGRATIONS_DIR = "${cfg.packages.backend}/share/directo/migrations";
        } // bendEnv "directo-roll" // lib.optionalAttrs development {
          DATABASE_URL = devDatabaseUrl;
        };

        serviceConfig = {
          Type            = "oneshot";
          RemainAfterExit = true;
          StateDirectory  = "directo-roll";
          TimeoutStartSec = "20min";
          ExecStart = lib.concatStringsSep " " [
            "${cfg.packages.roll}/bin/directo-roll"
            "${cfg.packages.backend}"
            "directo-backend.service"   (toString cfg.ports.backend)  (unitToken "directo-backend")
            "directo-backend-b.service" (toString cfg.ports.backendB) (unitToken "directo-backend-b")
          ];
        } // bendRuntime "directo-roll" // lib.optionalAttrs production {
          EnvironmentFile = [ backendEnvFile ];
        };
      };
    })

    (lib.mkIf development {
      networking.hosts."127.0.0.1" = [ cfg.serverName ];

      services.postgresql.authentication = lib.mkAfter ''
        host all ${cfg.database.user} 127.0.0.1/32 trust
        host all ${cfg.database.user} ::1/128      trust
      '';
    })

    # `options ? age` guards the attribute so this module evaluates without
    # agenix (e.g. development mode); production asserts agenix is present.
    (lib.mkIf production (lib.optionalAttrs (options ? age) {
      age.secrets = secretDecls;
    }))

    (lib.mkIf production {
      assertions = [
        {
          assertion = options ? age;
          message = "services.directo.profile production mode requires the agenix NixOS module to be imported.";
        }
      ];

      services.postgresql.authentication = lib.mkAfter ''
        local all ${cfg.database.user} md5
        host  all ${cfg.database.user} 127.0.0.1/32 md5
        host  all ${cfg.database.user} ::1/128 md5
      '';

      systemd.services.postgresql-setup.postStart = lib.mkAfter ''
        pw="$(${pkgs.coreutils}/bin/cat ${dbPasswordFile})"
        ${config.services.postgresql.package}/bin/psql \
          -v ON_ERROR_STOP=1 -d postgres -v pw="$pw" <<'SQL'
        ALTER USER ${cfg.database.user} WITH PASSWORD :'pw';
        SQL
      '';

      services.nginx.virtualHosts.${cfg.serverName} = {
        enableACME = true;
        forceSSL   = true;
      };

      security.acme = {
        acceptTerms = true;
        defaults.email = cfg.acmeEmail;
      };

      systemd.services.directo-migrate.serviceConfig = hardening;
    })
  ]);
}
