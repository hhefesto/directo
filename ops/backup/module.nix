# services.directo-backup: on the backup primary (olimpo), the nightly
# backup and the hourly catch-up mirror to delfos (directo-backup.bend says
# what each does; infra/topology.nix gives the copies' roles, and the spec's
# Copies rule and backup laws are about them).
#
# The owner, 11-26: "olimpo pulls a nightly dump from xty over ssh into a
# local restic repo, with a copy on delfos".  2026-12-02 (three hosts, no
# OVH): delfos is a laptop, off at 02:15 on 11-30, 12-01 and 12-02, so the
# copy also runs every hour; it does nothing but look while delfos is away
# and catches up the moment it is on the LAN.
#
# Both runs hold one lock (flock), so a copy never meets a backup.
{ defaultBend }:
{ config, lib, pkgs, ... }:
let
  cfg = config.services.directo-backup;
  pkg = import ./package.nix { inherit pkgs; bend = cfg.bend; };
  locked = what: "${pkgs.util-linux}/bin/flock ${cfg.lockFile} ${pkg}/bin/directo-backup ${what}";
  unit = description: what: {
    inherit description;
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment.RESTIC_PASSWORD_FILE = cfg.passwordFile;
    serviceConfig = {
      Type = "oneshot";
      User = cfg.user;
      ExecStart = locked what;
    };
  };
in
{
  options.services.directo-backup = {
    enable = lib.mkEnableOption "directo's nightly backup from xty, its drill, and the copy to delfos";
    bend = lib.mkOption {
      type = lib.types.package;
      default = defaultBend pkgs.stdenv.hostPlatform.system;
      defaultText = "directo's bend-frp Bend (2.0.39)";
      description = "the Bend that builds directo-backup.bend";
    };
    user = lib.mkOption {
      type = lib.types.str;
      default = "hhefesto";
      description = "who runs it: xty's root takes this user's key, and the repos are this user's";
    };
    passwordFile = lib.mkOption {
      type = lib.types.str;
      description = "the restic repos' password (an agenix secret)";
    };
    lockFile = lib.mkOption {
      type = lib.types.str;
      default = "/home/hhefesto/backups/.directo-backup.lock";
    };
    at = lib.mkOption {
      type = lib.types.str;
      # before enc-update's hours (03:00-06:00), so a switch of xty never
      # meets a dump
      default = "*-*-* 02:15:00";
    };
    mirror = {
      enable = lib.mkOption { type = lib.types.bool; default = true; };
      every = lib.mkOption { type = lib.types.str; default = "hourly"; };
    };
  };

  config = lib.mkIf cfg.enable {
    # directo-backup status | drill | backup | mirror | retention, by hand
    environment.systemPackages = [ pkg ];

    systemd.services.directo-backup =
      unit "directo's database from xty into olimpo's restic repo, drilled on xty, copied to delfos" "backup";
    systemd.timers.directo-backup = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.at;
        Persistent = true;
      };
    };

    systemd.services.directo-backup-mirror = lib.mkIf cfg.mirror.enable
      (unit "olimpo's directo snapshots copied to delfos, if it is reachable (catch-up)" "mirror");
    systemd.timers.directo-backup-mirror = lib.mkIf cfg.mirror.enable {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.mirror.every;
        RandomizedDelaySec = "5min";
        Persistent = false;
      };
    };
  };
}
