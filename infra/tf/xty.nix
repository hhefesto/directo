# xty: directo's production box (Hetzner Cloud, cx33), in OpenTofu.
#
# The owner, 2026-11-26: "Don't work on OVH now.  Use xty for directo."  So
# what the lab was to show runs against xty instead, with these limits:
#
#   the server   a data source: OpenTofu reads it (its address, type and
#                protection) and cannot create, change, rebuild or delete it.
#                topology.nix keeps xty `tofu = false`, and the scope check
#                (spec/Check.bend) still proves no production host is an
#                OpenTofu instance.
#   its records  directo's two Cloudflare records, imported as they are, and
#                the binary cache's (cache.hhefesto.dev) and the xpsoasis
#                deck's (xpsoasis-devops.hhefesto.dev), made here; each
#                kept: a plan that would delete one is refused by plan-check
#                (spec/PlanCheck.bend) and by OpenTofu itself
#                (prevent_destroy).
#
# What OpenTofu does not do here: install, configure or deploy xty (that is
# ~/src/enc, by hand), or touch any other record in the zone.
#
# The state is local, encrypted by OpenTofu, and committed
# (infra/tf/xty/terraform.tfstate), like the bootstrap config's.
{ lib, topology, ... }:
let
  t = topology;
  x = t.hosts.xty;
  recordId = fqdn: builtins.replaceStrings [ "." ] [ "_" ] fqdn;
  # Each record as Cloudflare holds it on 2026-11-26 (read with the API), so
  # the import plans no change.  The ids are Cloudflare's, for the import
  # only; once imported, the state holds them.  A record with no id is made
  # by OpenTofu.
  records = {
    "cache.hhefesto.dev" = {
      id = null;
      comment = "directo's binary cache, served by xty (enc)";
    };
    "directo.hhefesto.dev" = {
      id = "bfcabdcf11c8f986db0df543c1f7a075";
      comment = "xty origin";
    };
    "directo-devops.hhefesto.dev" = {
      id = "95ecb28fc5aa38791295e666788d6904";
      comment = "directo-devops deck, served by xty (enc)";
    };
    # the xpsoasis deck (the owner, 2026-11-27: "also publish the xpsoasis
    # deck"); made here, like the cache's
    "xpsoasis-devops.hhefesto.dev" = {
      id = null;
      comment = "xpsoasis-devops deck, served by xty (enc)";
    };
    # xty's Prometheus UI, behind nginx's HTTPS and basic auth (the owner,
    # 2026-12-02: "Setup so that I can access Prometheus from a subdomain")
    "prometheus.hhefesto.dev" = {
      id = null;
      comment = "xty's Prometheus, served by xty (enc)";
    };
  };
  ip = "\${data.hcloud_server.xty.ipv4_address}";
in
assert lib.sort lib.lessThan (lib.attrNames records) == lib.sort lib.lessThan x.dns;
{
  terraform.required_providers = {
    hcloud.source = "hetznercloud/hcloud";
    cloudflare.source = "cloudflare/cloudflare";
  };

  terraform.backend.local.path = "terraform.tfstate";

  # the tokens come from HCLOUD_TOKEN and CLOUDFLARE_API_TOKEN (`nix run .#tf`
  # sets them from mode-600 files and never prints them)
  provider.hcloud = { };
  provider.cloudflare = { };

  data.hcloud_server.xty.name = x.hcloud.server;
  data.cloudflare_zone.zone.filter.name = t.zone;

  resource.cloudflare_dns_record = lib.mapAttrs' (fqdn: r: {
    name = recordId fqdn;
    value = {
      zone_id = "\${data.cloudflare_zone.zone.id}";
      name = fqdn;
      type = "A";
      # the record follows the server: if xty's address changed, the plan
      # would show this record moving with it
      content = ip;
      proxied = true;
      ttl = 1; # automatic, as Cloudflare requires for proxied records
      inherit (r) comment;
      lifecycle.prevent_destroy = true;
    };
  }) records;

  import = lib.mapAttrsToList (fqdn: r: {
    to = "cloudflare_dns_record.${recordId fqdn}";
    id = "${x.cloudflare.zoneId}/${r.id}";
  }) (lib.filterAttrs (_: r: r.id != null) records);

  # `nix run .#tf-hosts -- xty` writes these two into infra/hosts.json
  output.hosts.value.xty.ipv4 = ip;
  output.dns.value = lib.mapAttrsToList (fqdn: _: {
    name = fqdn;
    host = "xty";
    ip = "\${cloudflare_dns_record.${recordId fqdn}.content}";
  }) records;

  # Hetzner's own guards on the server: a delete or a rebuild (a reinstall
  # from an image) from the console or the API is refused while they are
  # on.  OpenTofu cannot set them here (the server is a data source and the
  # token reads only), so it is an output, and `nix run .#tf -- xty plan` and
  # `drift` warn, every time, while it is false.  The owner turns them on in
  # the Hetzner console (Server -> Protection), or with a read-write token:
  #   hcloud server enable-protection xty delete rebuild
  output.xty_protected.value = "\${data.hcloud_server.xty.delete_protection && data.hcloud_server.xty.rebuild_protection}";

  # what the deck and the owner read: the server's own protections
  output.xty.value = {
    server_type = "\${data.hcloud_server.xty.server_type}";
    location = "\${data.hcloud_server.xty.location}";
    delete_protection = "\${data.hcloud_server.xty.delete_protection}";
    rebuild_protection = "\${data.hcloud_server.xty.rebuild_protection}";
    backups = "\${data.hcloud_server.xty.backups}";
  };
}
