# directo's infrastructure, as a flake-parts module.  infra/README.md says
# what is where and who may run what; in short:
#
#   checks  (anyone, CI)  the spec's proofs, the flake's facts, the OpenTofu
#                         configs, the lab's system; each gate has a test
#                         that must fail
#   apps    (a person)    nix run .#tf -- <state|lab|xty> <plan|apply|...>,
#                         .#tf-hosts, .#lab-secrets, .#lab-install,
#                         .#lab-deploy, .#lab-drill, .#cache-push
#
# Nothing here builds, deploys or configures production: topology.nix declares
# xty so that spec/Check.bend can prove no OpenTofu instance, deploy-rs node
# or CI build names it.  What a person may do to xty from here: `tf xty`
# reads the server and keeps its Cloudflare records, and `cache-push xty`
# uploads signed files into the one directory enc's directo-cache.nix lets
# it write (rrsync).
{ inputs, self, lib, ... }:
let
  system = "x86_64-linux";
  topology = import ./topology.nix;
  keys = import ../secrets/keys.nix;
  hostsJson = builtins.fromJSON (builtins.readFile ./hosts.json);
  addrs = lib.mapAttrs (_: v: v.ipv4) hostsJson.hosts;
  withFlag = flag: lib.filterAttrs (_: h: h.${flag}) topology.hosts;

  tfConfig = name: inputs.terranix.lib.terranixConfiguration {
    inherit system;
    modules = [ ./tf/${name}.nix ];
    extraArgs = { inherit topology keys; };
  };
  tf = { state = tfConfig "state"; lab = tfConfig "lab"; xty = tfConfig "xty"; };

  nixosFor = name: inputs.nixpkgs-infra.lib.nixosSystem {
    specialArgs = { inherit inputs self topology keys; hostName = name; };
    modules = [ ./hosts/${name}.nix ];
  };

  # a deploy-rs node exists once OpenTofu has given the host an address
  deployable = lib.filterAttrs (n: _: addrs ? ${n}) (withFlag "deploy");

  facts = import ./facts.nix { inherit lib; };
  flakeFacts = facts {
    hosts = topology.hosts;
    inherit addrs;
    tofu = lib.attrNames (tf.lab.config.resource.ovh_cloud_project_instance or { });
    deploy = lib.attrNames self.deploy.nodes;
    ci = lib.attrNames self.nixosConfigurations;
    dns = hostsJson.dns;
  };
  # what the checks must catch: production in OpenTofu and deploy-rs, two
  # hosts on one address, a record off its host's address, an undeclared
  # OpenTofu host
  badFacts = facts {
    hosts = topology.hosts;
    addrs = { lab = "192.0.2.10"; xty = "192.0.2.10"; };
    tofu = [ "lab" "xty" ];
    deploy = [ "lab" "xty" ];
    ci = [ "lab" ];
    dns = [{ name = "directo-lab.hhefesto.dev"; host = "lab"; ip = "192.0.2.99"; }];
  };
in
{
  flake = {
    nixosConfigurations = lib.mapAttrs (name: _: nixosFor name)
      (lib.filterAttrs (_: h: h.deploy || h.ci) topology.hosts);

    deploy.nodes = lib.mapAttrs (name: _: {
      hostname = addrs.${name};
      sshUser = "root";
      # as oasis-infra: a rollback that fires on a slow ssh reconnect has
      # cost an outage (2026-07-07); a person watches each lab deploy instead
      magicRollback = false;
      autoRollback = false;
      profiles.system.path =
        inputs.deploy-rs.lib.${system}.activate.nixos self.nixosConfigurations.${name};
    }) deployable;
  };

  perSystem = { pkgs, ... }:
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

      tofu = ipkgs.opentofu.withPlugins (p: [ p.ovh_ovh p.cloudflare_cloudflare p.hetznercloud_hcloud ]);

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

      # fixtures for planCheck's own tests
      planDeleting = address: ipkgs.writeText "plan.json" (builtins.toJSON {
        resource_changes = [
          { address = "ovh_cloud_project_instance.lab"; change.actions = [ "create" ]; }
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

      tfApp = ipkgs.writeShellApplication {
        name = "tf";
        runtimeInputs = [ tofu planCheck ipkgs.age ipkgs.jq ipkgs.git ipkgs.coreutils ];
        text = ''
          ${die}
          ${repoRoot}
          [ $# -ge 2 ] || die "usage: tf <state|lab|xty> <plan|apply|destroy|drift|creds|output|show|state|import|validate> [args]"
          cfg=$1 cmd=$2
          shift 2
          case $cfg in
            state) conf=${tf.state} ;;
            lab) conf=${tf.lab} ;;
            xty) conf=${tf.xty} ;;
            *) die "no OpenTofu config named $cfg (state, lab or xty)" ;;
          esac
          work=$root/infra/tf/$cfg
          mkdir -p "$work"
          cd "$work"
          ln -sf "$conf" config.tf.json

          # credentials, never printed: OVH for the lab and its state bucket,
          # Cloudflare for the records, Hetzner Cloud (read: xty is a data
          # source) for xty
          if [ "$cfg" != xty ]; then
            ${private "ovh_env" "\${DIRECTO_OVH_ENV:-$HOME/ovh-directo-olimpo.env}"}
            set -a
            # shellcheck disable=SC1090
            . "$ovh_env"
            set +a
            [ -n "''${TF_VAR_ovh_project:-}" ] || die "$ovh_env sets no TF_VAR_ovh_project"
          fi
          if [ "$cfg" != state ]; then
            ${private "cf" "\${DIRECTO_CF_TOKEN_FILE:-$HOME/cloudflare-api-token}"}
            CLOUDFLARE_API_TOKEN=$(tr -d '\n' < "$cf")
            export CLOUDFLARE_API_TOKEN
          fi
          if [ "$cfg" = lab ]; then
            ${private "s3_env" "$HOME/.config/directo-infra/state-s3.env"}
            set -a
            # shellcheck disable=SC1090
            . "$s3_env"
            set +a
          fi
          if [ "$cfg" = xty ]; then
            ${private "hc" "\${DIRECTO_HCLOUD_TOKEN_FILE:-$HOME/xty-api-token}"}
            HCLOUD_TOKEN=$(tr -d '\n' < "$hc")
            export HCLOUD_TOKEN
          fi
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

          case $cmd in
            plan) plan "$@" ;;
            apply)
              ${person "tf apply"}
              apply_saved ;;
            destroy)
              ${person "tf destroy"}
              [ "$cfg" = lab ] || die "the state bucket is never destroyed from here"
              plan -destroy "$@"
              apply_saved ;;
            drift)
              # drift: the world no longer matches the state
              tofu init -input=false >/dev/null
              tofu plan -input=false -refresh-only -detailed-exitcode "$@" ;;
            creds)
              [ "$cfg" = state ] || die "creds: only the state config has them"
              mkdir -p "$HOME/.config/directo-infra"
              umask 077
              tofu output -json state_s3 \
                | jq -r '"AWS_ACCESS_KEY_ID=\(.access_key_id)\nAWS_SECRET_ACCESS_KEY=\(.secret_access_key)"' \
                > "$HOME/.config/directo-infra/state-s3.env"
              echo "wrote ~/.config/directo-infra/state-s3.env" ;;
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
          cfg=''${1:-lab}
          case $cfg in lab|xty) ;; *) die "usage: tf-hosts [lab|xty]" ;; esac
          # the config's outputs: from its state once applied, else from its
          # saved plan, which plan-check passed (plan.ok holds its hash)
          out=$(tf "$cfg" output -json)
          if [ "$(jq 'has("hosts")' <<<"$out")" != true ]; then
            w=$root/infra/tf/$cfg
            { [ -f "$w/plan.ok" ] && (cd "$w" && sha256sum -c --quiet plan.ok); } \
              || die "$cfg has no state and no checked plan: nix run .#tf -- $cfg plan"
            out=$(jq '.planned_values.outputs' "$w/plan.json")
          fi
          # this config's hosts and records replace their old entries; the
          # other config's stay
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

      labSecrets = ipkgs.writeShellApplication {
        name = "lab-secrets";
        runtimeInputs = [ tfApp ipkgs.jq ipkgs.age ipkgs.git ];
        text = ''
          ${die}
          ${repoRoot}
          umask 077
          tf lab output -json restic \
            | jq -r '"AWS_ACCESS_KEY_ID=\(.access_key_id)\nAWS_SECRET_ACCESS_KEY=\(.secret_access_key)"' \
            | age -r ${lib.escapeShellArg keys.admin} -r ${lib.escapeShellArg keys.lab} \
                -o "$root/secrets/lab/restic-env.age"
          echo "wrote secrets/lab/restic-env.age (to admin and the lab); commit it, then deploy"
        '';
      };

      labAddr = ''
        ip=$(jq -r '.hosts.lab.ipv4 // empty' "$root/infra/hosts.json")
        [ -n "$ip" ] || die "infra/hosts.json has no lab address: nix run .#tf-hosts"
      '';

      labInstall = ipkgs.writeShellApplication {
        name = "lab-install";
        runtimeInputs = [ ipkgs.nixos-anywhere ipkgs.age ipkgs.jq ipkgs.git ipkgs.openssh ];
        text = ''
          ${die}
          ${repoRoot}
          ${person "lab-install"}
          ${labAddr}
          ${ageKey}
          echo "nixos-anywhere ERASES the disk of $ip (the lab) and installs .#lab"
          ${confirm "install lab"}
          files=$(mktemp -d)
          trap 'rm -rf "$files"' EXIT
          umask 077
          mkdir -p "$files/etc/ssh"
          age -d -i "$age_key" -o "$files/etc/ssh/ssh_host_ed25519_key" "$root/secrets/lab/host-key.age"
          echo ${lib.escapeShellArg keys.lab} > "$files/etc/ssh/ssh_host_ed25519_key.pub"
          nixos-anywhere --flake "$root#lab" --target-host "debian@$ip" -i "$age_key" \
            --extra-files "$files" --build-on local
        '';
      };

      labDeploy = ipkgs.writeShellApplication {
        name = "lab-deploy";
        runtimeInputs = [ inputs.deploy-rs.packages.${system}.default ipkgs.jq ipkgs.git ];
        text = ''
          ${die}
          ${repoRoot}
          ${person "lab-deploy"}
          ${labAddr}
          ${ageKey}
          deploy --ssh-opts "-i $age_key" "$root#lab" "$@"
        '';
      };

      labDrill = ipkgs.writeShellApplication {
        name = "lab-drill";
        runtimeInputs = [ ipkgs.openssh ipkgs.jq ipkgs.git ];
        text = ''
          ${die}
          ${repoRoot}
          ${labAddr}
          ${ageKey}
          # a fresh dump and snapshot, then the restore: the newest snapshot
          # must hold what the database holds
          ssh -i "$age_key" "root@$ip" '
            systemctl start postgresqlBackup-directo.service &&
            systemctl start restic-backups-lab.service &&
            directo-restore-drill'
        '';
      };

      # Signs and uploads what CI and the lab would otherwise build: the
      # BendTT kernel and its Lean, bend, OpenTofu with its providers, the
      # infra apps, and (to the lab's bucket) the lab's whole system (the
      # ghcjs frontend in it).
      #
      #   cache-push xty   to cache.hhefesto.dev: only the paths
      #                    cache.nixos.org lacks are signed here, into a file
      #                    cache on olimpo, and rsynced to xty, whose
      #                    directo-cache user may write that directory and
      #                    nothing else (rrsync).  The key stays here.
      #   cache-push lab   to the lab's OVH bucket (phase 2, paused)
      cachePush = ipkgs.writeShellApplication {
        name = "cache-push";
        runtimeInputs = [ tfApp ipkgs.age ipkgs.jq ipkgs.git ipkgs.curl ipkgs.rsync
          ipkgs.openssh ipkgs.findutils ipkgs.coreutils ];
        text = ''
          ${die}
          ${repoRoot}
          ${person "cache-push"}
          [ $# -eq 1 ] || die "usage: cache-push <xty|lab>"
          ${ageKey}
          work=$(mktemp -d)
          trap 'rm -rf "$work"' EXIT
          umask 077
          age -d -i "$age_key" -o "$work/signing-key" "$root/secrets/infra/cache-signing-key.age"
          tools=("$root#bendtt" "$root#lean4" "$root#bend" "$root#tofu" "$root#infra-tools")
          if [ "$1" = xty ]; then
            files=''${DIRECTO_CACHE_FILES:-$HOME/.cache/directo-nix-cache}
            ip=$(jq -r .hosts.xty.ipv4 "$root/infra/hosts.json")
            [ -n "$ip" ] && [ "$ip" != null ] || die "no xty address in infra/hosts.json (nix run .#tf-hosts -- xty)"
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
            echo "pushed: $(cat "$work/tops" | tr '\n' ' ')"
            echo "substituter: ${topology.hosts.xty.cache.url}  trusted key: ${keys.cache}"
            exit 0
          fi
          [ "$1" = lab ] || die "no cache named $1 (xty or lab)"
          creds=$(tf lab output -json cache)
          AWS_ACCESS_KEY_ID=$(jq -r .cache_writer.access_key_id <<<"$creds")
          AWS_SECRET_ACCESS_KEY=$(jq -r .cache_writer.secret_access_key <<<"$creds")
          export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
          unset creds
          paths=$(nix build --no-link --print-out-paths "''${tools[@]}" \
            "$root#nixosConfigurations.lab.config.system.build.toplevel")
          # shellcheck disable=SC2086
          nix copy --to "${cacheUrl}&secret-key=$work/signing-key" $paths
          echo "pushed: $paths"
          echo "substituter: ${cacheUrl}  trusted key: ${keys.cache}"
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
      cacheUrl = "s3://${topology.ovh.buckets.cache}?endpoint=s3.${topology.ovh.s3Region}.io.cloud.ovh.net&region=${topology.ovh.s3Region}&compression=zstd";
    in
    {
      packages = {
        inherit bend bendtt lean4 tofu;
        facts = ipkgs.writeText "Facts.bend" flakeFacts;
        tf-state-config = tf.state;
        tf-lab-config = tf.lab;
        tf-xty-config = tf.xty;
        # every app at once (`nix build .#infra-tools` shellchecks them all)
        infra-tools = ipkgs.symlinkJoin {
          name = "directo-infra-tools";
          paths = [ tfApp tfHosts labSecrets labInstall labDeploy labDrill specApp planCheck cachePush ];
        };
      };

      apps = {
        tf = app tfApp;
        tf-hosts = app tfHosts;
        lab-secrets = app labSecrets;
        lab-install = app labInstall;
        lab-deploy = app labDeploy;
        lab-drill = app labDrill;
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

        # a plan that replaces the kept state bucket is refused; one that
        # replaces a lab instance is not
        plan-check-must-fail = ipkgs.runCommand "directo-plan-check-must-fail" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          if plan-check ${planDeleting "ovh_cloud_project_storage.state"} ${tf.state} > log 2>&1; then
            cat log; echo "plan-check passed a plan that deletes the kept state bucket" >&2; exit 1
          fi
          cat log; grep -q 'SOME PROOFS FAIL' log; cp log $out
        '';
        plan-check = ipkgs.runCommand "directo-plan-check" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          plan-check ${planDeleting "ovh_cloud_project_instance.lab"} ${tf.lab} > log 2>&1 || { cat log; exit 1; }
          cat log; grep -q 'ALL PROOFS CHECK' log; cp log $out
        '';
        # a plan that deletes (or replaces) one of directo's production
        # records is refused
        plan-check-xty-must-fail = ipkgs.runCommand "directo-plan-check-xty-must-fail" { nativeBuildInputs = [ planCheck ]; } ''
          export HOME=$TMPDIR
          if plan-check ${planDeleting "cloudflare_dns_record.directo_hhefesto_dev"} ${tf.xty} > log 2>&1; then
            cat log; echo "plan-check passed a plan that deletes directo.hhefesto.dev" >&2; exit 1
          fi
          cat log; grep -q 'SOME PROOFS FAIL' log; cp log $out
        '';

        # the OpenTofu configs are valid against the providers' schemas
        # (offline: the providers come from the store)
        tf-validate = ipkgs.runCommand "directo-tf-validate" { nativeBuildInputs = [ tofu ]; } ''
          export HOME=$TMPDIR
          for c in state:${tf.state} lab:${tf.lab} xty:${tf.xty}; do
            mkdir -p ''${c%%:*}; cd ''${c%%:*}
            cp ''${c#*:} config.tf.json
            tofu init -backend=false -input=false -no-color > init.log 2>&1 || { cat init.log; exit 1; }
            tofu validate -no-color
            cd ..
          done
          touch $out
        '';

        # every nixosConfiguration evaluates (CI evaluated only some, once, in
        # oasis-infra, and master broke unseen); building them is CI's job
        nixos-eval = ipkgs.writeText "directo-nixos-eval"
          (lib.concatStringsSep "\n" (lib.mapAttrsToList
            (n: c: "${n} ${builtins.unsafeDiscardStringContext c.config.system.build.toplevel.drvPath}")
            self.nixosConfigurations));
      };
    };
}
