# directo's machines: the one source of truth.  Everything else reads it:
#
#   infra/tf/lab.nix   the OpenTofu resources (hosts with `tofu`)
#   infra/default.nix  the deploy-rs nodes (hosts with `deploy`) and the
#                      nixosConfigurations CI evaluates (hosts with `ci`)
#   infra/facts.nix    the facts spec/Check.bend checks
#
# No address is typed here.  The provider assigns it, `nix run .#tf-hosts`
# writes it to infra/hosts.json, and that file is committed and reviewed.
{
  # the Cloudflare zone the lab's name lives in; directo's production names
  # are in it too, imported into infra/tf/xty.nix and kept there
  zone = "hhefesto.dev";

  # OVH Public Cloud: the region and the API endpoint
  ovh = {
    endpoint = "ovh-ca";
    region = "BHS5";        # Beauharnois, Canada: the closest to Querétaro
    s3Region = "bhs";       # Object Storage's endpoint name for the same place
    storageRegion = "BHS";  # and its region_name
    # bucket names are global across OVH, hence the owner in them
    buckets = {
      state = "hhefesto-directo-tofu-state";
      restic = "hhefesto-directo-lab-restic";
      cache = "hhefesto-directo-nix-cache";
    };
  };

  hosts = {
    # production: xty, configured and deployed by hand, through ~/src/enc.
    # Declared so the scope check can prove no tool here deploys, builds or
    # makes it.  OpenTofu only reads the server (infra/tf/xty.nix: a data
    # source) and keeps its Cloudflare records: directo's two, imported, and
    # the binary cache's, made by OpenTofu (the owner, 2026-11-26: "Do
    # everything that doesn't need extra renting.  You have xty and
    # olimpo").  The cache is static files on xty that olimpo signs and
    # uploads (`nix run .#cache-push -- xty`); xty never holds its key.
    xty = {
      env = "prod";
      production = true;
      tofu = false;
      deploy = false;
      ci = false;
      hcloud.server = "xty";
      cloudflare.zoneId = "b641959f82dda3c6bcd4e17d9a5f39c1"; # hhefesto.dev
      dns = [ "directo.hhefesto.dev" "directo-devops.hhefesto.dev" "cache.hhefesto.dev" "xpsoasis-devops.hhefesto.dev" ];
      # enc's directo-cache.nix on xty: nginx serves `dir`; `user` may only
      # rsync into it (rrsync), with olimpo's key
      cache = {
        url = "https://cache.hhefesto.dev";
        user = "directo-cache";
        dir = "/var/lib/directo-cache";
      };
    };

    # development: olimpo runs directo.local, also through enc
    olimpo = {
      env = "dev";
      production = false;
      tofu = false;
      deploy = false;
      ci = false;
      dns = [ ];
    };

    # the lab: one OVH instance OpenTofu makes and destroys
    lab = {
      env = "lab";
      production = false;
      tofu = true;
      deploy = true;
      ci = true;
      instanceName = "directo-lab";
      flavor = "d2-4";      # 2 vCPU, 4 GB, 50 GB, hourly
      image = "Debian 12";  # only for nixos-anywhere's kexec; NixOS replaces it
      disk = "/dev/sda";
      dns = [ "directo-lab.hhefesto.dev" ];
      # what the lab's backups must hold, and how old the newest may be
      backup = {
        paths = [ "/var/backup/postgresql" ];
        maxAgeHours = 26;
      };
    };
  };
}
