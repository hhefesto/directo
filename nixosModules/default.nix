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

    packages = {
      backend = lib.mkOption {
        type = lib.types.package;
        default = selfPackages.directo-backend-bundle;
        description = "The directo backend bundle (bin/directo-backend, bin/directo-migrate, share/directo/migrations): the Bend one by default; directo-backend-bundle-haskell is the Servant one.";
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
      systemd.services.directo-backend = {
        description = "directo backend";
        wantedBy    = [ "multi-user.target" ];
        after       = [ "postgresql.service" "postgresql-setup.service" "directo-migrate.service" ];
        requires    = [ "postgresql.service" "postgresql-setup.service" "directo-migrate.service" ];

        environment = {
          DIRECTO_PORT            = toString cfg.ports.backend;
          DIRECTO_PUBLIC_BASE_URL = publicBaseUrl;
        } // bendEnv "directo-backend" // lib.optionalAttrs production {
          DIRECTO_COOKIE_SECURE = "1";
        } // lib.optionalAttrs development {
          DATABASE_URL = devDatabaseUrl;
        };

        serviceConfig = {
          ExecStart   = "${cfg.packages.backend}/bin/directo-backend";
          Restart     = "on-failure";
          DynamicUser = true;
        } // bendRuntime "directo-backend" // lib.optionalAttrs (production || cfg.secrets.backendEnvFile != null) {
          # In development an explicit backendEnvFile can supply optional
          # credentials (Mercado Pago token, Google OAuth client id/secret).
          EnvironmentFile = [ backendEnvFile ];
        };
      };

      # ── nginx ──
      services.nginx = {
        enable = true;
        virtualHosts.${cfg.serverName} = {
          listen = [
            { addr = "0.0.0.0"; port = cfg.ports.nginx; }
            { addr = "[::]";    port = cfg.ports.nginx; }
          ] ++ lib.optionals production [
            { addr = "0.0.0.0"; port = 443; ssl = true; }
            { addr = "[::]";    port = 443; ssl = true; }
          ];
          root = cfg.packages.staticRoot;
          locations."/" = {
            tryFiles = "$uri $uri/ /index.html";
          };
          locations."= /admin" = {
            return = "302 /admin/";
          };
          locations."/admin/" = {
            alias = "${cfg.packages.staticRoot}/admin/";
            tryFiles = "$uri $uri/ /admin/index.html";
          };
          locations."/api/" = {
            proxyPass = "http://127.0.0.1:${toString cfg.ports.backend}";
            recommendedProxySettings = true;
          };
        };
      };

      networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall
        ([ cfg.ports.nginx ] ++ lib.optional production 443);
    }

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

      # The backend runs as DynamicUser and cannot read a 0400 root-owned
      # secret directly; systemd hands it a private copy.
      systemd.services.directo-backend.environment.DIRECTO_ADMIN_PASSWORD_HASH_FILE =
        "/run/credentials/directo-backend.service/admin-hash";

      systemd.services.directo-backend.serviceConfig = hardening // {
        LoadCredential = [ "admin-hash:${adminHashFile}" ];
      };

      systemd.services.directo-migrate.serviceConfig = hardening;
    })
  ]);
}
