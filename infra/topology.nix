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
  # the Cloudflare zone the lab's name lives in (directo's production name,
  # directo.hhefesto.dev, is in it too, and is not OpenTofu's)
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
    # production: xty, by hand, through ~/src/enc.  Declared so the scope
    # check can prove no tool here touches it.
    xty = {
      env = "prod";
      production = true;
      tofu = false;
      deploy = false;
      ci = false;
      dns = [ "directo.hhefesto.dev" ];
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
