# directo's infrastructure, as a flake-parts module.  infra/README.md says
# what is where and who may run what; in short:
#
#   checks  (anyone, CI)  the spec's proofs, the flake's facts, the OpenTofu
#                         config, the stage's VMs (evaluated); each gate has
#                         a test that must fail
#   apps    (a person)    nix run .#tf -- xty <plan|apply|drift|...>,
#                         .#tf-hosts, .#stage, .#cache-push, .#spec
#
# Three machines and no cloud lab (topology.nix): xty is production, olimpo
# the workstation, controller, stage and first backup copy, delfos the
# second copy.  Nothing here builds, deploys or configures any of them: enc
# does (its gated deploy-xty), and topology.nix declares the hosts so that
# spec/Check.bend can prove no OpenTofu instance, deploy-rs node or CI build
# names production.  What a person may do to xty from here: `tf xty` reads
# the server and keeps its Cloudflare records, and `cache-push` uploads
# signed files into the one directory enc's directo-cache.nix lets it write
# (rrsync).
{ inputs, self, lib, ... }:
let
  system = "x86_64-linux";
  topology = import ./topology.nix;
  keys = import ../secrets/keys.nix;
  hostsJson = builtins.fromJSON (builtins.readFile ./hosts.json);
  addrs = lib.mapAttrs (_: v: v.ipv4) hostsJson.hosts;

  tfConfig = name: inputs.terranix.lib.terranixConfiguration {
    inherit system;
    modules = [ ./tf/${name}.nix ];
    extraArgs = { inherit topology keys; };
  };
  # one OpenTofu config: xty's (its server read, its records kept)
  tf = { xty = tfConfig "xty"; };

  # the stage: hosts CI evaluates are the ones whose VM checks all exist
  stageHosts = lib.filterAttrs
    (_: h: h.ci && lib.all (c: self.checks.${system} ? ${c}) (h.checks or [ ]))
    topology.hosts;

  facts = import ./facts.nix { inherit lib; };
  flakeFacts = facts {
    hosts = topology.hosts;
    inherit addrs;
    # what OpenTofu would make: a server resource.  xty is a data source, so
    # this is empty, and TofuIsNix checks that topology.nix says the same
    tofu = lib.attrNames (tf.xty.config.resource.hcloud_server or { });
    deploy = lib.attrNames (self.deploy.nodes or { });
    ci = lib.attrNames stageHosts;
    dns = hostsJson.dns;
  };
  # what the checks must catch: production in OpenTofu and deploy-rs, two
  # hosts on one address, a record off its host's address, an undeclared
  # OpenTofu host, backups on production, two on one host, no mirror
  badFacts = facts {
    hosts = topology.hosts;
    addrs = { olimpo = "192.0.2.10"; xty = "192.0.2.10"; };
    tofu = [ "xty" ];
    deploy = [ "xty" ];
    ci = [ "stage" ];
    dns = [{ name = "directo.hhefesto.dev"; host = "xty"; ip = "192.0.2.99"; }];
    copies = [ { host = "xty"; role = "primary"; } { host = "xty"; role = "primary"; } ];
  };
in
{
  perSystem = { pkgs, config, ... }:
    let
      ipkgs = inputs.nixpkgs-infra.legacyPackages.${system};

      # Bend, with the BendTT kernel `--verdict` checks with: Lean v4.34.0
      # builds bendtt.lean once, in the store (as bend-frp and ana do)
      lean4 = ipkgs.callPackage ./nix/lean4.nix { };
      bendPkg = inputs.bend2.packages.${system}.default;
      bendtt = ipkgs.runCommandCC "bendtt" { nativeBuildInputs = [ lean4 ]; } ''
        export HOME=$TMPDIR LEAN_CC=${ipkgs.stdenv.cc}/bin/cc
        cp ${bendPkg}/libexec/bend/bend2/bendtt.lean .
        lean -c bendtt.c bendtt.lean
        leanc -O3 -DNDEBUG bendtt.c -o bendtt
        install -Dm755 bendtt $out/bin/bendtt
      '';
      bend = ipkgs.writeShellScriptBin "bend" ''
        export BEND_NO_TELEMETRY=1
        export BENDTT="''${BENDTT:-${bendtt}/bin/bendtt}"
        exec ${bendPkg}/bin/bend "$@"
      '';

      tofu = ipkgs.opentofu.withPlugins (p: [ p.cloudflare_cloudflare p.hetznercloud_hcloud ]);

      spec = builtins.path { path = ../spec; name = "directo-spec"; };

      # run `script` in a writable copy of spec/, with bend on PATH
      inSpec = name: script: ipkgs.runCommand "directo-${name}" { nativeBuildInputs = [ bend ipkgs.jq ]; } ''
        export HOME=$TMPDIR
        cp -r ${spec} spec
        chmod -R u+w spec
        cd spec
        ${script}
      '';
      # the file must check, with the kernel
      holds = file: ''
        bend ${file} --verdict > log 2>&1 || { cat log; exit 1; }
        cat log
        grep -q 'ALL PROOFS CHECK' log
        cp log $out
      '';
      # the file must not check: a gate that cannot fail proves nothing
      fails = file: ''
        if bend ${file} --verdict > log 2>&1; then
          cat log
          echo "${file} checked, and it must not: this gate could pass on anything" >&2
          exit 1
        fi
        cat log
        grep -q 'SOME PROOFS FAIL' log
        cp log $out
      '';

      # A saved plan deletes no kept resource: reads `tofu show -json` and
      # the config, writes PlanFacts.bend, and has Bend check PlanCheck.bend
      planCheck = ipkgs.writeShellApplication {
        name = "plan-check";
        runtimeInputs = [ bend ipkgs.jq ipkgs.coreutils ];
        text = ''
          plan=$1 config=$2
          # addresses Bend can quote plainly; anything else fails closed
          lit='if all(test("^[A-Za-z0-9._:/@-]+$")) then map("\"" + . + "\"") | "[" + join(", ") + "]" else error("an address Bend cannot quote: \(.)") end'
          deletes=$(jq -r "[.resource_changes[]? | select(.change.actions | index(\"delete\")) | .address] | $lit" "$plan")
          keeps=$(jq -r "[(.resource // {}) | to_entries[] | .key as \$t | .value | to_entries[] | select(.value.lifecycle.prevent_destroy == true) | \"\(\$t).\(.key)\"] | $lit" "$config")
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          cp -r ${spec}/. "$work/"
          chmod -R u+w "$work"
          {
            echo "import Base"
            echo "def deletes() -> List<&2, String>:"
            echo "  $deletes"
            echo "def keeps() -> List<&2, String>:"
            echo "  $keeps"
          } > "$work/PlanFacts.bend"
          echo "plan-check: deletes $deletes; kept $keeps"
          (cd "$work" && bend PlanCheck.bend --verdict)
        '';
      };

      # fixtures for planCheck's own tests: a plan that makes one record and
      # deletes (replaces) another
      planDeleting = address: ipkgs.writeText "plan.json" (builtins.toJSON {
        resource_changes = [
          { address = "cloudflare_dns_record.scratch_hhefesto_dev"; change.actions = [ "create" ]; }
          { inherit address; change.actions = [ "delete" "create" ]; }
        ];
      });

      die = ''die () { echo "$*" >&2; exit 1; }'';
      repoRoot = ''
        root=$(git rev-parse --show-toplevel 2>/dev/null) || die "run this inside the directo repository"
        [ -f "$root/infra/topology.nix" ] || die "$root is not directo (no infra/topology.nix)"
      '';
      # only a person, at a terminal, outside CI
      person = what: ''
        [ -t 0 ] && [ -z "''${CI:-}" ] || die "${what} is run by a person at a terminal, never by CI"
      '';
      confirm = phrase: ''
        printf 'type "%s" to go on: ' "${phrase}"
        read -r answer
        [ "$answer" = "${phrase}" ] || die "not confirmed; nothing done"
      '';
      ageKey = ''age_key=''${DIRECTO_AGE_KEY:-$HOME/.ssh/hetzner_ed25519}'';
      # a credential file: present, and readable by its owner only
      private = var: path: ''
        ${var}=${path}
        [ -f "''$${var}" ] || die "missing ''$${var} (infra/README.md says what goes in it)"
        [ "$(stat -c %a "''$${var}")" = 600 ] || die "''$${var} must be mode 600"
      '';

      # OpenTofu on xty's config.  State is local, encrypted by OpenTofu
      # (AES-GCM, enforced) and committed: one operator, on olimpo, so no
      # remote state or lock is needed (the OVH bucket is gone with OVH).
      tfApp = ipkgs.writeShellApplication {
        name = "tf";
        runtimeInputs = [ tofu planCheck ipkgs.age ipkgs.jq ipkgs.git ipkgs.coreutils ];
        text = ''
          ${die}
          ${repoRoot}
          [ $# -ge 2 ] || die "usage: tf xty <plan|apply|drift|output|show|state|import|validate> [args]"
          cfg=$1 cmd=$2
          shift 2
          case $cfg in
            xty) conf=${tf.xty} ;;
            *) die "no OpenTofu config named $cfg (only xty: there is no lab and no state bucket)" ;;
          esac
          work=$root/infra/tf/$cfg
          mkdir -p "$work"
          cd "$work"
          ln -sf "$conf" config.tf.json

          # credentials, never printed: Cloudflare for the records, Hetzner
          # Cloud (read: xty is a data source) for the server
          ${private "cf" "\${DIRECTO_CF_TOKEN_FILE:-$HOME/cloudflare-api-token}"}
          CLOUDFLARE_API_TOKEN=$(tr -d '\n' < "$cf")
          export CLOUDFLARE_API_TOKEN
          ${private "hc" "\${DIRECTO_HCLOUD_TOKEN_FILE:-$HOME/xty-api-token}"}
          HCLOUD_TOKEN=$(tr -d '\n' < "$hc")
          export HCLOUD_TOKEN
          ${ageKey}
          pass=$(age -d -i "$age_key" "$root/secrets/infra/tofu-passphrase.age") || die "cannot decrypt the state passphrase with $age_key"
          TF_ENCRYPTION=$(cat <<HCL
          key_provider "pbkdf2" "main" {
            passphrase = "$pass"
          }
          method "aes_gcm" "main" {
            keys = key_provider.pbkdf2.main
          }
          state {
            method = method.aes_gcm.main
            enforced = true
          }
          plan {
            method = method.aes_gcm.main
            enforced = true
          }
          HCL
          )
          export TF_ENCRYPTION
          unset pass

          plan () {
            tofu init -input=false >/dev/null
            rm -f plan.bin plan.json plan.ok
            tofu plan -input=false -out=plan.bin "$@"
            tofu show -json plan.bin > plan.json
            plan-check plan.json config.tf.json || die "the plan deletes a kept resource: not saved for apply"
            sha256sum plan.bin > plan.ok
            echo "saved: $work/plan.bin (apply it with: nix run .#tf -- $cfg apply)"
          }
          apply_saved () {
            if ! { [ -f plan.ok ] && sha256sum -c --quiet plan.ok; }; then
              die "no checked plan: run nix run .#tf -- $cfg plan first"
            fi
            tofu show plan.bin | tail -n 3
            ${confirm "apply $cfg"}
            tofu apply -input=false plan.bin
            rm -f plan.bin plan.json plan.ok
          }

          # Hetzner's delete and rebuild protection (infra/tf/xty.nix's
          # output xty_protected): read live, warned about while off
          protected () {
            p=$(tofu plan -input=false -refresh-only -no-color 2>/dev/null \
              | sed -n 's/.*xty_protected *= *\(true\|false\).*/\1/p' | tail -n 1)
            [ -n "$p" ] || p=$(tofu output -raw xty_protected 2>/dev/null || echo unknown)
            [ "$p" = true ] \
              || echo "WARNING: xty's Hetzner delete/rebuild protection is $p, not on: hcloud server enable-protection xty delete rebuild (a read-write token), or the console" >&2
          }

          case $cmd in
            plan) plan "$@"; protected ;;
            apply)
              ${person "tf apply"}
              apply_saved ;;
            destroy)
              die "nothing is destroyed from here: xty is production and its records are kept" ;;
            drift)
              # drift: the world no longer matches the state
              tofu init -input=false >/dev/null
              protected
              tofu plan -input=false -refresh-only -detailed-exitcode "$@" ;;
            *)
              tofu init -input=false >/dev/null
              tofu "$cmd" "$@" ;;
          esac
        '';
      };

      tfHosts = ipkgs.writeShellApplication {
        name = "tf-hosts";
        runtimeInputs = [ tfApp ipkgs.jq ipkgs.git ];
        text = ''
          ${die}
          ${repoRoot}
          cfg=''${1:-xty}
          [ "$cfg" = xty ] || die "usage: tf-hosts [xty]"
          out=$(tf "$cfg" output -json)
          [ "$(jq 'has("hosts")' <<<"$out")" = true ] || die "xty has no state: nix run .#tf -- xty plan, then apply"
          jq --argjson new "$out" '
            ($new.hosts.value) as $h
            | { hosts: (.hosts + $h),
                dns: ([.dns[] | select(.host as $n | $h | has($n) | not)] + $new.dns.value) }' \
            "$root/infra/hosts.json" > "$root/infra/hosts.json.new"
          mv "$root/infra/hosts.json.new" "$root/infra/hosts.json"
          git -C "$root" diff --stat -- infra/hosts.json
          echo "review and commit infra/hosts.json: the flake reads the hosts' addresses from it"
        '';
      };

      # The stage gate, on olimpo: production's profile in NixOS VMs (v1 ->
      # v2 -> a bad migration refused -> v3, rolled under load).  What the
      # OVH lab was for, with nothing rented.  enc's deploy-xty is the next
      # step, and a person takes it.
      stageApp = ipkgs.writeShellApplication {
        name = "stage";
        runtimeInputs = [ ipkgs.git ipkgs.coreutils ];
        text = ''
          ${die}
          ${repoRoot}
          [ -e /dev/kvm ] || die "the stage's VMs want /dev/kvm (olimpo has it)"
          commit=$(git -C "$root" rev-parse --short HEAD)
          dirty=$(git -C "$root" status --porcelain | head -1)
          [ -z "$dirty" ] || echo "note: the tree has uncommitted changes; the stage runs them, not $commit"
          for c in ${lib.concatStringsSep " " topology.hosts.stage.checks}; do
            echo "== stage: $c ($commit)"
            nix build --no-link -L "$root#checks.${system}.$c"
          done
          echo "stage passed at $commit: it may go to xty (enc: nix run .#deploy-xty)"
        '';
      };

      # Signs and uploads what CI would otherwise build: the BendTT kernel
      # and its Lean, bend, OpenTofu with its providers, and the infra apps,
      # to cache.hhefesto.dev.  Only the paths cache.nixos.org lacks are
      # signed here, into a file cache on olimpo, and rsynced to xty, whose
      # directo-cache user may write that directory and nothing else
      # (rrsync).  The key stays here.
      cachePush = ipkgs.writeShellApplication {
        name = "cache-push";
        runtimeInputs = [ ipkgs.age ipkgs.jq ipkgs.git ipkgs.curl ipkgs.rsync
          ipkgs.openssh ipkgs.findutils ipkgs.coreutils ];
        text = ''
          ${die}
          ${repoRoot}
          ${person "cache-push"}
          [ "''${1:-xty}" = xty ] || die "usage: cache-push [xty]: xty is the only cache"
          ${ageKey}
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          umask 077
          age -d -i "$age_key" -o "$work/signing-key" "$root/secrets/infra/cache-signing-key.age"
          tools=("$root#bendtt" "$root#lean4" "$root#bend" "$root#tofu" "$root#infra-tools")
          files=''${DIRECTO_CACHE_FILES:-$HOME/.cache/directo-nix-cache}
          ip=$(jq -r .hosts.xty.ipv4 "$root/infra/hosts.json")
          [ -n "$ip" ] && [ "$ip" != null ] || die "no xty address in infra/hosts.json (nix run .#tf-hosts)"
          nix build --no-link --print-out-paths "''${tools[@]}" > "$work/tops"
          # shellcheck disable=SC2046
          nix path-info -r $(cat "$work/tops") | sort -u > "$work/closure"
          # what cache.nixos.org has, a client takes from there
          sed 's|^/nix/store/\([a-z0-9]*\)-.*|\1|' "$work/closure" \
            | xargs -P 32 -I{} curl -s -o /dev/null -w '%{http_code} {}\n' "https://cache.nixos.org/{}.narinfo" \
            | awk '$1 == 200 { print $2 }' | sort -u > "$work/upstream"
          grep -v -F -f "$work/upstream" "$work/closure" > "$work/push" || true
          echo "closure $(wc -l < "$work/closure") paths; on cache.nixos.org $(wc -l < "$work/upstream"); to sign and upload $(wc -l < "$work/push")"
          mkdir -p "$files"
          # the whole closure into the file cache here (a binary cache keeps
          # no path whose references it lacks); only the paths
          # cache.nixos.org lacks go to xty
          # shellcheck disable=SC2046
          nix copy --to "file://$files?compression=zstd&secret-key=$work/signing-key" $(cat "$work/tops")
          while read -r p; do
            h=''${p#/nix/store/}
            h=''${h%%-*}
            [ -f "$files/$h.narinfo" ] || die "$p is not in $files"
            sed -n 's/^URL: //p' "$files/$h.narinfo" >> "$work/nars"
            echo "$h.narinfo" >> "$work/narinfos"
          done < "$work/push"
          ssh="ssh -i $HOME/.ssh/id_ed25519 -o IdentitiesOnly=yes"
          # the archives first, then the .narinfo files that point at them,
          # so no client sees a .narinfo whose archive is not there yet
          rsync -rt --chmod=D755,F644 -e "$ssh" --files-from="$work/nars" "$files/" "${topology.hosts.xty.cache.user}@$ip:"
          rsync -rt --chmod=D755,F644 -e "$ssh" --files-from="$work/narinfos" "$files/" "${topology.hosts.xty.cache.user}@$ip:"
          echo "pushed: $(tr '\n' ' ' < "$work/tops")"
          echo "substituter: ${topology.hosts.xty.cache.url}  trusted key: ${keys.cache}"
        '';
      };

      specApp = ipkgs.writeShellApplication {
        name = "spec";
        runtimeInputs = [ bend ipkgs.git ];
        text = ''
          ${die}
          ${repoRoot}
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          cp -r "$root/spec/." "$work/"
          cp ${ipkgs.writeText "Facts.bend" flakeFacts} "$work/Facts.bend"
          cd "$work"
          echo "== the laws (spec/PROOF.bend)"
          bend PROOF.bend --verdict
          echo "== the flake's facts (spec/Check.bend)"
          bend Check.bend --verdict
        '';
      };

      app = drv: { type = "app"; program = lib.getExe drv; };
    in
    {
      packages = {
        inherit bend bendtt lean4 tofu;
        facts = ipkgs.writeText "Facts.bend" flakeFacts;
        tf-xty-config = tf.xty;
        # every app at once (`nix build .#infra-tools` shellchecks them all)
        infra-tools = ipkgs.symlinkJoin {
          name = "directo-infra-tools";
          paths = [ tfApp tfHosts stageApp specApp planCheck cachePush ];
        };
      };

      apps = {
        tf = app tfApp;
        tf-hosts = app tfHosts;
        stage = app stageApp;
        spec = app specApp;
        plan-check = app planCheck;
        cache-push = app cachePush;
      };

      checks = {
        # the laws hold (bend's checker, then the BendTT kernel)
        spec = inSpec "spec" (holds "PROOF.bend");
        # ...and the check can fail: a law false on purpose is refused
        spec-must-fail = inSpec "spec-must-fail" (fails "FALSE.bend");

        # the flake's facts pass every rule
        facts = inSpec "facts" ''
          cp ${ipkgs.writeText "Facts.bend" flakeFacts} Facts.bend
          ${holds "Check.bend"}
        '';
        # ...and the rules catch what they are for
        facts-must-fail = inSpec "facts-must-fail" ''
          cp ${ipkgs.writeText "Facts.bend" badFacts} Facts.bend
          ${fails "Check.bend"}
        '';
        # ...naming each failure
        facts-bad-named = inSpec "facts-bad-named" ''
          cp ${ipkgs.writeText "Facts.bend" badFacts} Facts.bend
          ${holds "BadNamed.bend"}
        '';

        # a plan that deletes a record nobody keeps passes...
        plan-check = ipkgs.runCommand "directo-plan-check" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          plan-check ${planDeleting "cloudflare_dns_record.old_hhefesto_dev"} ${tf.xty} > log 2>&1 || { cat log; exit 1; }
          cat log; grep -q 'ALL PROOFS CHECK' log; cp log $out
        '';
        # ...one that deletes (or replaces) the binary cache's record is
        # refused...
        plan-check-must-fail = ipkgs.runCommand "directo-plan-check-must-fail" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          if plan-check ${planDeleting "cloudflare_dns_record.cache_hhefesto_dev"} ${tf.xty} > log 2>&1; then
            cat log; echo "plan-check passed a plan that deletes cache.hhefesto.dev" >&2; exit 1
          fi
          cat log; grep -q 'SOME PROOFS FAIL' log; cp log $out
        '';
        # ...and so is one that deletes directo's own
        plan-check-xty-must-fail = ipkgs.runCommand "directo-plan-check-xty-must-fail" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          if plan-check ${planDeleting "cloudflare_dns_record.directo_hhefesto_dev"} ${tf.xty} > log 2>&1; then
            cat log; echo "plan-check passed a plan that deletes directo.hhefesto.dev" >&2; exit 1
          fi
          cat log; grep -q 'SOME PROOFS FAIL' log; cp log $out
        '';

        # the OpenTofu config is valid against the providers' schemas
        # (offline: the providers come from the store)
        tf-validate = ipkgs.runCommand "directo-tf-validate" { nativeBuildInputs = [ tofu ]; } ''
          export HOME=$TMPDIR
          cp ${tf.xty} config.tf.json
          tofu init -backend=false -input=false -no-color > init.log 2>&1 || { cat init.log; exit 1; }
          tofu validate -no-color
          touch $out
        '';

        # directo-backup (ops/backup) builds, its laws checked by the kernel
        directo-backup = ipkgs.runCommand "directo-backup-laws" { nativeBuildInputs = [ bend ]; } ''
          export HOME=$TMPDIR
          cp ${../ops/backup/directo-backup.bend} directo-backup.bend
          bend directo-backup.bend --verdict > log 2>&1 || { cat log; exit 1; }
          cat log; grep -q 'ALL PROOFS CHECK' log
          ls -l ${import ../ops/backup/package.nix { pkgs = ipkgs; inherit bend; }}/bin/directo-backup > $out
        '';

        # the stage evaluates: each VM check topology.nix gives the stage,
        # down to its derivation (running them is olimpo's job, `nix run
        # .#stage`: CI's runners are no place for three VMs under load)
        nixos-eval = ipkgs.writeText "directo-nixos-eval"
          (lib.concatStringsSep "\n" (map
            (c: "stage ${c} ${builtins.unsafeDiscardStringContext config.checks.${c}.drvPath}")
            topology.hosts.stage.checks));
      };
    };
}
