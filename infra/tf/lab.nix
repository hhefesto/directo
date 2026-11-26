# The lab: what OpenTofu makes on OVH and Cloudflare.  Everything comes from
# topology.nix; only hosts with `tofu = true` get an instance, and the
# scope check (spec/Check.bend) proves no production host does.
#
# What OpenTofu does not do: install the OS (nixos-anywhere, `nix run
# .#lab-install`), configure the machine (NixOS, infra/hosts/lab.nix),
# deploy (deploy-rs, `nix run .#lab-deploy`) or hold secrets (agenix).  So an
# apply can never reinstall a box: `boot_from` is ignored after creation.
{ lib, topology, keys, ... }:
let
  t = topology;
  project = "\${var.ovh_project}";
  tofuHosts = lib.filterAttrs (_: h: h.tofu) t.hosts;
  restic = t.ovh.buckets.restic;
  # the instance's first IPv4 address
  ipv4 = name: "\${one([for a in ovh_cloud_project_instance.${name}.addresses : a.ip if a.version == 4])}";
  # one Cloudflare record per DNS name of each OpenTofu host
  records = lib.concatLists (lib.mapAttrsToList
    (name: h: map (fqdn: { inherit name fqdn; }) h.dns) tofuHosts);
  recordId = fqdn: builtins.replaceStrings [ "." ] [ "_" ] fqdn;
  cache = t.ovh.buckets.cache;
  cacheUser = u: {
    service_name = project;
    description = "directo binary cache, ${u} (infra/tf/lab.nix)";
    role_name = "objectstore_operator";
  };
  cacheCred = u: {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.${u}.id}";
  };
  cachePolicy = u: actions: {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.${u}.id}";
    policy = builtins.toJSON {
      Statement = [{
        Sid = "Cache";
        Effect = "Allow";
        Action = actions;
        Resource = [ "arn:aws:s3:::${cache}" "arn:aws:s3:::${cache}/*" ];
      }];
    };
  };
in
{
  terraform.required_providers = {
    ovh.source = "ovh/ovh";
    cloudflare.source = "cloudflare/cloudflare";
  };

  # the state: in the bucket infra/tf/state.nix made, locked with a lock
  # object beside it (OpenTofu >= 1.10), encrypted by OpenTofu itself
  terraform.backend.s3 = {
    bucket = t.ovh.buckets.state;
    key = "lab/terraform.tfstate";
    region = t.ovh.s3Region;
    endpoints.s3 = "https://s3.${t.ovh.s3Region}.io.cloud.ovh.net";
    use_path_style = true;
    use_lockfile = true;
    skip_credentials_validation = true;
    skip_region_validation = true;
    skip_requesting_account_id = true;
    skip_metadata_api_check = true;
    skip_s3_checksum = true;
  };

  variable.ovh_project = {
    type = "string";
    description = "The OVH Public Cloud project id (its service_name).";
  };

  provider.ovh.endpoint = t.ovh.endpoint;
  # the token comes from CLOUDFLARE_API_TOKEN (`nix run .#tf` sets it)
  provider.cloudflare = { };

  data.ovh_cloud_project_images.linux = {
    service_name = project;
    region = t.ovh.region;
    os_type = "linux";
  };

  data.ovh_cloud_project_flavors.all = {
    service_name = project;
    region = t.ovh.region;
  };

  data.cloudflare_zone.zone.filter.name = t.zone;

  resource.ovh_cloud_project_instance = lib.mapAttrs (name: h: {
    service_name = project;
    region = t.ovh.region;
    name = h.instanceName;
    billing_period = "hourly";
    flavor = [{
      flavor_id = "\${one([for f in data.ovh_cloud_project_flavors.all.flavors : f.id if f.name == \"${h.flavor}\" && f.os_type == \"linux\"])}";
    }];
    boot_from = [{
      image_id = "\${one([for i in data.ovh_cloud_project_images.linux.images : i.id if i.name == \"${h.image}\"])}";
    }];
    network = [{ public = true; }];
    ssh_key_create = [{
      name = "${h.instanceName}-admin";
      public_key = keys.admin;
    }];
    # nixos-anywhere replaces the image's OS, and a new image id or key
    # would make OpenTofu replace (wipe) the machine
    lifecycle.ignore_changes = [ "boot_from" "ssh_key_create" ];
  }) tofuHosts;

  resource.cloudflare_dns_record = builtins.listToAttrs (map (r: {
    name = recordId r.fqdn;
    value = {
      zone_id = "\${data.cloudflare_zone.zone.id}";
      name = r.fqdn;
      type = "A";
      content = ipv4 r.name;
      ttl = 300;
      proxied = false;
      comment = "directo ${r.name}: OpenTofu, directo/infra/tf/lab.nix";
    };
  }) records);

  # the lab's backups: versioned and object-locked, so the lab's own key
  # cannot erase what it wrote for a day (governance mode; the lab is
  # destroyed after its drill, so the period is short)
  resource.ovh_cloud_project_storage.restic = {
    service_name = project;
    region_name = t.ovh.storageRegion;
    name = restic;
    versioning.status = "enabled";
    object_lock = {
      status = "enabled";
      rule = { mode = "governance"; period = "P1D"; };
    };
  };

  resource.ovh_cloud_project_user.restic = {
    service_name = project;
    description = "directo lab restic (infra/tf/lab.nix)";
    role_name = "objectstore_operator";
  };

  resource.ovh_cloud_project_user_s3_credential.restic = {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.restic.id}";
  };

  # restic may read, add, and delete objects (its lock files).  On a
  # versioned, locked bucket a delete only adds a delete marker; erasing a
  # version (s3:DeleteObjectVersion) or lifting the lock
  # (s3:BypassGovernanceRetention) is not granted, so what the lab wrote
  # stays for the lock's period whatever the lab's key does.
  resource.ovh_cloud_project_user_s3_policy.restic = {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.restic.id}";
    policy = builtins.toJSON {
      Statement = [{
        Sid = "ResticNoErase";
        Effect = "Allow";
        Action = [ "s3:GetObject" "s3:PutObject" "s3:DeleteObject" "s3:ListBucket" "s3:GetBucketLocation" ];
        Resource = [ "arn:aws:s3:::${restic}" "arn:aws:s3:::${restic}/*" ];
      }];
    };
  };

  # The binary cache: a bucket of signed store paths (narinfo + nar), so CI
  # and the lab substitute Lean, the kernel and the ghcjs frontend instead
  # of building them.  The writer pushes from olimpo (`nix run
  # .#cache-push`); the reader only reads, and is the one CI may get.
  resource.ovh_cloud_project_storage.cache = {
    service_name = project;
    region_name = t.ovh.storageRegion;
    name = t.ovh.buckets.cache;
  };

  resource.ovh_cloud_project_user.cache_writer = cacheUser "cache_writer";
  resource.ovh_cloud_project_user.cache_reader = cacheUser "cache_reader";
  resource.ovh_cloud_project_user_s3_credential.cache_writer = cacheCred "cache_writer";
  resource.ovh_cloud_project_user_s3_credential.cache_reader = cacheCred "cache_reader";
  resource.ovh_cloud_project_user_s3_policy.cache_writer = cachePolicy "cache_writer"
    [ "s3:GetObject" "s3:PutObject" "s3:ListBucket" "s3:GetBucketLocation" ];
  resource.ovh_cloud_project_user_s3_policy.cache_reader = cachePolicy "cache_reader"
    [ "s3:GetObject" "s3:ListBucket" "s3:GetBucketLocation" ];

  output.cache = {
    sensitive = true;
    value = lib.genAttrs [ "cache_writer" "cache_reader" ] (u: {
      access_key_id = "\${ovh_cloud_project_user_s3_credential.${u}.access_key_id}";
      secret_access_key = "\${ovh_cloud_project_user_s3_credential.${u}.secret_access_key}";
    });
  };

  # `nix run .#tf-hosts` writes these two to infra/hosts.json
  output.hosts.value = lib.mapAttrs (name: _: { ipv4 = ipv4 name; }) tofuHosts;
  output.dns.value = map (r: {
    name = r.fqdn;
    host = r.name;
    ip = "\${cloudflare_dns_record.${recordId r.fqdn}.content}";
  }) records;

  # `nix run .#lab-secrets` encrypts this to the lab (secrets/lab/restic-env.age)
  output.restic = {
    sensitive = true;
    value = {
      repository = "s3:https://s3.${t.ovh.s3Region}.io.cloud.ovh.net/${restic}/lab";
      access_key_id = "\${ovh_cloud_project_user_s3_credential.restic.access_key_id}";
      secret_access_key = "\${ovh_cloud_project_user_s3_credential.restic.secret_access_key}";
    };
  };
}
