# The OVH lab: directo as production runs it (HTTPS, agenix, postgres), on a
# machine OpenTofu makes and nixos-anywhere installs.  Its secrets are its
# own (secrets/lab/), and payments are off: no Stripe or Mercado Pago key
# is in its environment.
{ config, lib, pkgs, inputs, self, topology, keys, hostName, ... }:
let
  h = topology.hosts.${hostName};
  fqdn = builtins.head h.dns;
  secret = name: owner: {
    file = self + "/secrets/lab/${name}.age";
    inherit owner;
    group = owner;
    mode = "0400";
  };
in
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.agenix.nixosModules.default
    self.nixosModules.default
    (import ./disko.nix { disk = h.disk; })
    "${inputs.nixpkgs-infra}/nixos/modules/profiles/qemu-guest.nix"
  ];

  system.stateVersion = "26.05";
  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = h.instanceName;

  # BIOS or UEFI: OVH's instances boot SeaBIOS today, but an image can ask
  # for UEFI, and a BIOS-only install would not boot there (xesoasis,
  # 2026-09).  GRUB goes on both: the MBR gap partition and a removable ESP.
  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
  };

  # OVH hands the public IPv4 out by DHCP on the first NIC
  networking.useNetworkd = true;
  systemd.network.networks."10-uplink" = {
    matchConfig.Name = "en* eth*";
    networkConfig.DHCP = "ipv4";
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };
  users.users.root.openssh.authorizedKeys.keys = [ keys.admin ];
  services.fail2ban.enable = true;

  # agenix decrypts with the host key nixos-anywhere installed
  age.identityPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  age.secrets = {
    lab-db-password = secret "db-password" "postgres";
    lab-backend-env = secret "backend-env" "root";
    lab-admin-hash = secret "admin-hash" "root";
    lab-restic-password = secret "restic-password" "root";
  } // lib.optionalAttrs (builtins.pathExists (self + "/secrets/lab/restic-env.age")) {
    lab-restic-env = secret "restic-env" "root";
  };

  services.directo.profile = {
    enable = true;
    mode = "production";
    serverName = fqdn;
    ports = { nginx = 80; backend = 3002; };
    # by path, not config.age.secrets.*.path: the profile decides which
    # secrets it declares from these, and agenix reads age.secrets back
    secrets = {
      dbPasswordFile = "${config.age.secretsDir}/lab-db-password";
      backendEnvFile = "${config.age.secretsDir}/lab-backend-env";
      adminPasswordHashFile = "${config.age.secretsDir}/lab-admin-hash";
    };
  };

  # Backups: a dump every night, then restic to the object-locked bucket.
  # spec/Model.bend's Bk.fresh is what "fresh" means: some snapshot at most
  # h.backup.maxAgeHours old holds every path of h.backup.paths.
  services.postgresqlBackup = {
    enable = true;
    databases = [ "directo" ];
    location = builtins.head h.backup.paths;
    startAt = "*-*-* 03:00:00";
  };

  services.restic.backups.lab = lib.mkIf (config.age.secrets ? lab-restic-env) {
    initialize = true;
    repositoryFile = pkgs.writeText "lab-restic-repository"
      "s3:https://s3.${topology.ovh.s3Region}.io.cloud.ovh.net/${topology.ovh.buckets.restic}/lab";
    passwordFile = config.age.secrets.lab-restic-password.path;
    environmentFile = config.age.secrets.lab-restic-env.path;
    paths = h.backup.paths;
    timerConfig = {
      OnCalendar = "*-*-* 03:30:00";
      Persistent = true;
    };
  };

  # The restore drill: the newest snapshot, restored into a scratch
  # database, must hold what the live database holds.  `nix run
  # .#lab-drill` runs it over ssh; it prints the counts it compared.
  environment.systemPackages = [
    pkgs.restic
    (pkgs.writeShellApplication {
      name = "directo-restore-drill";
      runtimeInputs = [ pkgs.restic config.services.postgresql.package pkgs.gzip pkgs.coreutils pkgs.findutils ];
      text = ''
        set -a
        # shellcheck disable=SC1091
        . ${config.age.secrets.lab-restic-env.path or "/dev/null"}
        set +a
        export RESTIC_REPOSITORY_FILE=${config.services.restic.backups.lab.repositoryFile or "/dev/null"}
        export RESTIC_PASSWORD_FILE=${config.age.secrets.lab-restic-password.path}
        work=$(mktemp -d /var/tmp/drill.XXXXXX)
        trap 'rm -rf "$work"; runuser -u postgres -- dropdb --if-exists directo_drill' EXIT
        restic snapshots --latest 1
        restic restore latest --target "$work"
        dump=$(find "$work" -name 'directo.sql.gz' | head -1)
        test -n "$dump" || { echo "drill: no directo.sql.gz in the newest snapshot" >&2; exit 1; }
        runuser -u postgres -- dropdb --if-exists directo_drill
        runuser -u postgres -- createdb directo_drill
        gunzip -c "$dump" | runuser -u postgres -- psql -q -v ON_ERROR_STOP=1 directo_drill >/dev/null
        # exact row counts, table by table
        count () {
          for t in $(runuser -u postgres -- psql -At "$1" -c "select tablename from pg_tables where schemaname = 'public' order by 1"); do
            printf "%s=%s " "$t" "$(runuser -u postgres -- psql -At "$1" -c "select count(*) from \"$t\"")"
          done
        }
        live=$(count directo); restored=$(count directo_drill)
        echo "live:     $live"
        echo "restored: $restored"
        test "$live" = "$restored" || { echo "drill: FAILED, the restore differs" >&2; exit 1; }
        echo "drill: ok"
      '';
    })
  ];
}
