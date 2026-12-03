# directo's machines: the one source of truth.  Everything else reads it:
#
#   infra/tf/xty.nix   the OpenTofu config (xty's Cloudflare records; the
#                      server itself only read)
#   infra/default.nix  the stage gate CI evaluates (hosts with `ci`)
#   infra/facts.nix    the facts spec/Check.bend checks
#
# Three machines, no cloud lab (the owner, 2026-12-02: "we currently don't
# have OVH servers.  Redesign for just xty, olimpo and delfos").  The OVH
# lab's job, a production-mode directo that is not production, is done by
# NixOS VMs on olimpo: the `stage` entry below.
#
# No address is typed here: `nix run .#tf-hosts -- xty` reads xty's from
# Hetzner and writes it to infra/hosts.json, which is committed and reviewed.
# olimpo and delfos are on the home LAN (enc's lan-cache.nix); OpenTofu
# knows neither.
{
  # the Cloudflare zone directo's names live in (infra/tf/xty.nix keeps them)
  zone = "hhefesto.dev";

  hosts = {
    # production: xty (Hetzner Cloud cx33), configured and deployed by hand,
    # through ~/src/enc's gated `nix run .#deploy-xty`.  Declared so the
    # scope check can prove no tool here deploys, builds or makes it.
    # OpenTofu only reads the server (a data source) and keeps its
    # Cloudflare records.  It also serves the binary cache: static files
    # that olimpo signs and uploads (`nix run .#cache-push`); xty never holds
    # the signing key.
    xty = {
      env = "prod";
      production = true;
      tofu = false;
      deploy = false;
      ci = false;
      hcloud.server = "xty";
      cloudflare.zoneId = "b641959f82dda3c6bcd4e17d9a5f39c1"; # hhefesto.dev
      dns = [ "directo.hhefesto.dev" "directo-devops.hhefesto.dev" "cache.hhefesto.dev" "xpsoasis-devops.hhefesto.dev" "prometheus.hhefesto.dev" ];
      # enc's directo-cache.nix on xty: nginx serves `dir`; `user` may only
      # rsync into it (rrsync), with olimpo's key
      cache = {
        url = "https://cache.hhefesto.dev";
        user = "directo-cache";
        dir = "/var/lib/directo-cache";
      };
    };

    # olimpo: the workstation.  Development (directo.local), the controller
    # (enc's deploy-xty, cache-push, `nix run .#tf`), the stage's VMs, and
    # the first backup copy: enc's directo-backup.nix pulls a dump from xty
    # every night at 02:15, keeps it in restic and restores it in a drill.
    olimpo = {
      env = "dev";
      production = false;
      tofu = false;
      deploy = false;
      ci = false;
      dns = [ ];
      backup = {
        role = "primary";
        repo = "/home/hhefesto/backups/directo-restic";
        maxAgeHours = 26;
      };
      lanCache = true;
    };

    # delfos: the laptop.  The second backup copy, mirrored from olimpo
    # whenever it is awake on the LAN (enc's directo-backup-mirror timer
    # catches up; it is often off at 02:15), and a LAN cache peer.
    delfos = {
      env = "dev";
      production = false;
      tofu = false;
      deploy = false;
      ci = false;
      dns = [ ];
      backup = {
        role = "mirror";
        repo = "/home/hhefesto/backups/directo-restic";
        # a laptop: a copy a week old still saves the business if olimpo's
        # disk dies, and it must never be older than that
        maxAgeHours = 168;
      };
      lanCache = true;
    };

    # the stage: production's profile (HTTPS off, agenix-style credentials,
    # PostgreSQL, two instances behind nginx, directo-roll) in NixOS VMs that
    # olimpo runs: directo's checks rehearsal, rehearsal-first and
    # rehearsal-prod.  Not a machine: no address, no record, nothing rented.
    stage = {
      env = "stage";
      production = false;
      tofu = false;
      deploy = false;
      ci = true;
      runsOn = "olimpo";
      checks = [ "rehearsal" "rehearsal-first" "rehearsal-prod" ];
      dns = [ ];
    };
  };
}
