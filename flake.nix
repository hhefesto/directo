{
  description = "directo — tienda de refacciones: a Bend backend and bend-frp pages (the Servant backend and the Reflex-DOM pages kept beside them, to compare against)";

  nixConfig = {
    allow-import-from-derivation = true;
    extra-substituters        = [ "https://nixcache.reflex-frp.org" ];
    extra-trusted-public-keys = [
      "ryantrinkle.com-1:JJiAKaRv9mwhkerZRpQmMkMsk+p2JXCetKFVJFgZB6Y="
    ];
  };

  inputs = {
    nixpkgs.url       = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url   = "github:hercules-ci/flake-parts";
    haskell-flake.url = "github:srid/haskell-flake";
    agenix.url        = "github:ryantm/agenix";
    # bend-frp: the pages' FRP library (web/ imports ../../bend-frp/), and the
    # pinned Bend (2.0.39) every Bend half is built with
    bend-frp.url = "github:hhefesto/bend-frp";
    # the Bend libraries, a repository each, put beside this repo in the
    # build as server/, shared/ and web/ import them (../../bend-NAME/), each
    # on this flake's bend-frp and on the others here (as mugen-app has them)
    bend-wire    = { url = "github:hhefesto/bend-wire";    inputs.bend-frp.follows = "bend-frp"; };
    bend-json    = { url = "github:hhefesto/bend-json";    inputs.bend-frp.follows = "bend-frp"; };
    bend-text    = { url = "github:hhefesto/bend-text";    inputs.bend-frp.follows = "bend-frp"; };
    bend-time    = { url = "github:hhefesto/bend-time";    inputs.bend-frp.follows = "bend-frp"; };
    bend-radix   = { url = "github:hhefesto/bend-radix";   inputs.bend-frp.follows = "bend-frp"; };
    bend-sha2    = { url = "github:hhefesto/bend-sha2";    inputs.bend-frp.follows = "bend-frp"; };
    bend-entropy = { url = "github:hhefesto/bend-entropy"; inputs.bend-frp.follows = "bend-frp"; };
    bend-bcrypt  = { url = "github:hhefesto/bend-bcrypt";  inputs.bend-frp.follows = "bend-frp"; };
    bend-route = {
      url = "github:hhefesto/bend-route";
      inputs = { bend-frp.follows = "bend-frp"; bend-json.follows = "bend-json"; bend-wire.follows = "bend-wire"; };
    };
    bend-files = {
      url = "github:hhefesto/bend-files";
      inputs = {
        bend-frp.follows = "bend-frp"; bend-text.follows = "bend-text";
        bend-time.follows = "bend-time"; bend-wire.follows = "bend-wire";
      };
    };

    # Infrastructure tooling (OpenTofu and its providers, Bend) comes from a
    # newer nixpkgs than the app, so the app's nixpkgs does not move.  See
    # infra/README.md.
    nixpkgs-infra.url = "github:NixOS/nixpkgs/nixos-unstable";
    terranix = {
      url = "github:terranix/terranix";
      inputs.nixpkgs.follows = "nixpkgs-infra";
      inputs.flake-parts.follows = "flake-parts";
    };
    # Bend 2 checks the spec (spec/): the laws, and the facts pulled out of
    # this flake.  `--verdict` rechecks every proof with the BendTT kernel,
    # which Lean v4.34.0 builds (infra/nix/lean4.nix).  2.0.39, the release
    # bend-frp, horas and ana build with, so the kernel is one build for all.
    bend2 = {
      url = "github:bendlang/bend/0ba4e5ec0d3c9e93d653883b9184488468040001";
      inputs.nixpkgs.follows = "nixpkgs-infra";
    };
  };

  outputs = inputs@{ self, nixpkgs, flake-parts, haskell-flake, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [ haskell-flake.flakeModule ./infra ];

      flake.nixosModules.default = import ./nixosModules/default.nix inputs.self;
      # directo's operations, used by ~/src/enc (moved here from enc on
      # 2026-12-02: "bring in everything related to directo into the
      # regular ~/src/directo repo"): the binary cache on xty, and the
      # nightly backup with its drill and its catch-up mirror on olimpo
      flake.nixosModules.directo-cache = import ./ops/cache/module.nix;
      flake.nixosModules.directo-backup = import ./ops/backup/module.nix {
        defaultBend = system: inputs.bend-frp.packages.${system}.bend;
      };

      perSystem = { self', system, pkgs, lib, config, ... }:
        let
          ghcVer = "ghc910";

          # GHC's native JS backend via the javascript-unknown-ghcjs target.
          jsPkgs = pkgs.pkgsCross.ghcjs.haskell.packages.${ghcVer};

          directoSharedJs   = jsPkgs.callCabal2nix "directo-shared" ./shared {};
          directoFrontendJs = (jsPkgs.callCabal2nix "directo-frontend" ./frontend {
            directo-shared = directoSharedJs;
          }).overrideAttrs (_: { dontStrip = true; });

          # The Reflex-DOM pages: the client SPA at /, the admin SPA at
          # /admin/; each page loads only all.js. Kept to compare against
          # (web/test/pages.sh).
          websiteReflex = pkgs.runCommand "directo-website-reflex" {} ''
            install -Dm644 ${directoFrontendJs}/bin/directo-client.jsexe/all.js "$out/all.js"
            install -Dm644 ${directoFrontendJs}/bin/directo-admin.jsexe/all.js  "$out/admin/all.js"
            install -m644  ${./index.html}       "$out/index.html"
            install -m644  ${./admin-index.html} "$out/admin/index.html"
            cp -r ${./frontend/static} "$out/static"
          '';

          # The Servant backend and its directo-migrate, with the
          # migrations. Kept to compare against (server/test/compare.sh,
          # server/test/migrate.sh).
          backendBundleHaskell = pkgs.runCommand "directo-backend-bundle-haskell" {} ''
            mkdir -p "$out/bin" "$out/share/directo/migrations"
            cp -r ${self'.packages.directo-backend}/bin/. "$out/bin/"
            cp ${./backend/migrations}/*.sql "$out/share/directo/migrations/"
          '';

          # The Haskell backend as production ran it before the Bend port: the
          # six migrations, V007 not among them. The rehearsals of the first
          # deploys start from it, as xty did (2026-11-27).
          backendBundleHaskellSix = pkgs.runCommand "directo-backend-bundle-haskell-six" {} ''
            cp -r ${backendBundleHaskell} "$out"
            chmod -R u+w "$out"
            rm "$out/share/directo/migrations/V007__prune.sql"
          '';

          # The pinned Bend, from bend-frp (telemetry off; `--verdict` works
          # with Lean 4.34.0 in PATH, bend-frp's lean4)
          bend = inputs.bend-frp.packages.${system}.bend;
          lean4 = inputs.bend-frp.packages.${system}.lean4;

          # What the Bend builds see: this repo's Bend halves, with bend-frp
          # and the libraries beside it as their imports expect
          # (../../bend-frp/, ../../bend-NAME/). The checks see the tests and
          # probes too; the builds do not (a test or a README changed rebuilds
          # nothing).
          checkFiles = lib.fileset.unions [ ./server ./shared ./web ./backend/migrations ./backend/held ];
          tests = lib.fileset.unions [
            ./server/test ./server/probe ./shared/probe ./web/test ./web/probe
            (lib.fileset.fileFilter (f: f.hasExt "md") ./.)
          ];
          srcOf = files: lib.fileset.toSource { root = ./.; fileset = files; };
          buildSrc = srcOf (lib.fileset.difference checkFiles tests);
          checkSrc = srcOf checkFiles;
          bendLibs = [ "wire" "route" "json" "text" "time" "files" "radix" "sha2" "entropy" "bcrypt" ];
          inBendOf = src: name: inputs': script:
            pkgs.runCommandCC "directo-${name}" { nativeBuildInputs = [ bend ] ++ inputs'; } ''
              export HOME=$TMPDIR
              mkdir w
              cp -r ${src} w/directo
              cp -r ${inputs.bend-frp} w/bend-frp
              ${lib.concatMapStrings (n: "cp -r ${inputs."bend-${n}"} w/bend-${n}\n") bendLibs}
              chmod -R u+w w
              cd w/directo
              ${script}
            '';
          inBend = inBendOf buildSrc;

          # What the Bend programs run, Base having no call for it: psql (every
          # query, and the migrations), curl (HTTPS to the payment providers
          # and Google), chmod (PGPASSFILE's mode)
          shims = lib.makeBinPath [ pkgs.postgresql pkgs.curl pkgs.coreutils ];

          # The backend in Bend (server/Main.bend) and directo-migrate in Bend
          # (server/Migrate.bend), with the migrations: the Haskell bundle's
          # layout, so the NixOS module runs either. Their C effects
          # (bend-wire's and bend-files' effs/) are built in by bend with
          # clang; psql, curl and chmod are put in their PATH.
          backendBundle = inBend "backend-bundle" [ pkgs.clang pkgs.makeBinaryWrapper ] ''
            cd server
            bend Main.bend -o directo-backend 2>&1 | tee build.log
            bend Migrate.bend -o directo-migrate 2>&1 | tee -a build.log
            ! grep -q 'SOME PROOFS FAIL' build.log
            mkdir -p "$out/bin" "$out/share/directo/migrations"
            for b in directo-backend directo-migrate; do
              install -Dm755 $b "$out/bin/$b"
              wrapProgram "$out/bin/$b" --prefix PATH : ${shims}
            done
            cp ../backend/migrations/*.sql "$out/share/directo/migrations/"
            # the contracts this release holds back, announced for the next
            # one (backend/held/README.md; Deploy.bend's Gate.judge); none
            # since V007 ran (2026-11-27)
            mkdir -p "$out/share/directo/held"
            for f in ../backend/held/*.sql; do
              if [ -e "$f" ]; then cp "$f" "$out/share/directo/held/"; fi
            done
          '';

          # The first Bend release, as production ran it from 2026-11-27
          # (14:14, directo 8f64171): this one's programs with V007 held back
          # instead of run. The rehearsals deploy from it, as production did:
          # Haskell -> this (V007 announced) -> backendBundle (V007 run).
          backendBundleFirst = pkgs.runCommand "directo-backend-bundle-first" { } ''
            cp -r ${backendBundle} "$out"
            chmod -R u+w "$out"
            mv "$out/share/directo/migrations/V007__prune.sql" "$out/share/directo/held/"
          '';

          # directo-roll (server/Roll.bend): the deploy of two instances, one
          # at a time, behind the migrations gate (ports.backendB). It runs
          # systemctl, curl and coreutils, from its unit's PATH.
          roll = inBend "roll" [ pkgs.clang ] ''
            cd server
            bend Roll.bend -o directo-roll 2>&1 | tee build.log
            ! grep -q 'SOME PROOFS FAIL' build.log
            install -Dm755 directo-roll "$out/bin/directo-roll"
          '';

          # directo-load (server/test/Load.bend): the rehearsal's traffic
          load = inBendOf checkSrc "load" [ pkgs.clang pkgs.makeBinaryWrapper ] ''
            cd server/test
            bend Load.bend -o directo-load 2>&1 | tee build.log
            ! grep -q 'SOME PROOFS FAIL' build.log
            install -Dm755 directo-load "$out/bin/directo-load"
            wrapProgram "$out/bin/directo-load" --prefix PATH : ${lib.makeBinPath [ pkgs.curl ]}
          '';

          # The rehearsal's releases: v1 is the first Bend one
          # (backendBundleFirst); v2 adds a column (an expansion); v3bad drops
          # one nobody announced (a contract: the gate must refuse it); v3 runs
          # V007, which v1 and v2 hold back and so announce. Each copies the
          # one before, its programs included: the bundles differ in their
          # migrations only.
          bundleAfter = name: script: pkgs.runCommand "directo-backend-bundle-${name}" { } ''
            cp -r ${backendBundleFirst} "$out"
            chmod -R u+w "$out"
            cd "$out/share/directo/migrations"
            ${script}
          '';
          v2Sql = pkgs.writeText "V008__rehearsal.sql" ''
            -- the rehearsal: a column added, nullable (an expansion)
            ALTER TABLE products ADD COLUMN rehearsal TEXT;
          '';
          bundleV2 = bundleAfter "v2" "cp ${v2Sql} V008__rehearsal.sql";
          bundleV3bad = bundleAfter "v3bad" ''
            cp ${v2Sql} V008__rehearsal.sql
            echo 'ALTER TABLE contact_messages DROP COLUMN phone;' > V009__unannounced.sql
          '';
          bundleV3 = bundleAfter "v3" ''
            cp ${v2Sql} V008__rehearsal.sql
            cp ${./backend/migrations/V007__prune.sql} V007__prune.sql
          '';

          # The pages on bend-frp (web/build.sh: the storefront at /, the admin
          # at /admin/), and the site: them and the static files
          pages = inBend "pages" [ ] ''
            BEND=bend bash web/build.sh "$out"
          '';
          website = pkgs.runCommand "directo-website" {} ''
            mkdir -p "$out"
            cp -r ${pages}/. "$out/"
            chmod -R u+w "$out"
            cp -r ${./frontend/static} "$out/static"
          '';

          # Checks run in the Bend source (bend, lean, PostgreSQL, curl in PATH)
          inBendCheck = name: script:
            inBendOf checkSrc "check-${name}" [ pkgs.clang lean4 pkgs.postgresql pkgs.curl ] ''
              ${script}
            '';
        in {
          # Native GHC project: shared + backend (HLS, devshell, native build)
          haskellProjects.default = {
            projectRoot = ./.;
            basePackages = pkgs.haskell.packages.${ghcVer};
            autoWire = [ "packages" "checks" ];
            settings = {
              directo-backend.justStaticExecutables = true;
            };
            devShell = {
              tools = hp: { inherit (hp) cabal-install ghcid; };
              hlsCheck.enable = false;
            };
          };

          # The Bend halves: the default, and the NixOS module's
          packages.directo-backend-bundle = backendBundle;
          packages.directo-pages          = pages;
          packages.website                = website;
          packages.default                = website;
          packages.bend                   = bend;
          packages.directo-roll           = roll;
          packages.directo-load           = load;

          # The Haskell halves, kept to compare against
          packages.directo-frontend               = directoFrontendJs;
          packages.website-reflex                 = websiteReflex;
          packages.directo-backend-bundle-haskell = backendBundleHaskell;

          devShells.default = pkgs.mkShell {
            inputsFrom = [ config.haskellProjects.default.outputs.devShell ];
            packages = [
              inputs.agenix.packages.${system}.default
              pkgs.postgresql
              bend
              lean4
              pkgs.clang
            ];
          };

          apps.default = {
            type = "app";
            program = toString (pkgs.writeShellScript "serve-directo" ''
              ${pkgs.psmisc}/bin/fuser -k 8085/tcp 2>/dev/null || true
              echo "directo website served at http://localhost:8085 (static preview, no API)"
              exec ${pkgs.darkhttpd}/bin/darkhttpd ${self'.packages.website} \
                --port 8085 \
                --header 'Cache-Control: no-store, no-cache, must-revalidate, max-age=0'
            '');
          };

          checks = {
            inherit website;
            backend-bundle         = backendBundle;
            website-reflex         = websiteReflex;
            backend-bundle-haskell = backendBundleHaskell;

            # MD5 on RFC 1321's test suite, and the other probes of the pure
            # parts: every line "ok"
            probes = inBendCheck "probes" ''
              for p in server/probe/Md5.bend server/probe/Util.bend server/probe/Req.bend shared/probe/Int.bend; do
                echo "== $p"
                (cd "$(dirname "$p")" && bend "$(basename "$p")") 2>&1 | grep -v '^Hint' | tee log
                grep -q '^ok' log
                ! grep -q '^BAD' log
                cat log >> "$out"
              done
            '';

            # every module checks (bend --check-only: ALL PROOFS CHECK); the two
            # programs fail it only for the effects they run (Process.run,
            # files, sockets: "defs that depend on foreign effects"), nothing
            # else (bend exits 1 there). (PROPOSED.bend's laws are stated there, proved in
            # PROOF.bend: `proofs`.)
            modules = inBendCheck "modules" ''
              touch "$out"
              for f in server/{Aeson,Api,Auth,Conn,Db,Deploy,Http,Md5,OAuth,Pay,Pg,PROOF,Req,Roll,Util}.bend shared/{Int,Types}.bend \
                       web/{Admin,AdminGen,AdminState,AdminTypes,AdminView,Client,ClientGen,ClientNav,ClientState,ClientTypes,ClientView,Common,Gen}.bend; do
                echo "== $f" | tee -a "$out"
                (cd "$(dirname "$f")" && bend "$(basename "$f")" --check-only) 2>&1 | grep -v '^Hint' | tee log
                grep -qx 'ALL PROOFS CHECK' log
                cat log >> "$out"
              done
              for f in Main Migrate; do
                echo "== server/$f.bend" | tee -a "$out"
                (cd server && bend "$f.bend" --check-only || true) 2>&1 | grep -v '^Hint' | tee log
                [ "$(sed -n 1p log)" = 'SOME PROOFS FAIL' ]
                sed -n 2p log | grep -Eqx 'Error: [0-9]+ defs rely on unsafe or foreign code:'
                sed -n 3p log | grep -q '^defs that depend on foreign effects: '
                [ "$(wc -l < log)" = 3 ]
                cat log >> "$out"
              done
            '';

            # the laws of the pure parts: BendTT's kernel says ALL PROOFS CHECK
            proofs = inBendCheck "proofs" ''
              (cd server && bend PROOF.bend --verdict) 2>&1 | tee "$out"
              grep -q 'ALL PROOFS CHECK' "$out"
              ! grep -q 'SOME PROOFS FAIL' "$out"
            '';

            # the laws of a deploy that keeps the site up (server/DEPLOY.bend),
            # rechecked by BendTT's kernel
            deploy-proofs = inBendCheck "deploy-proofs" ''
              (cd server && bend DEPLOY_PROOF.bend --verdict) 2>&1 | grep -v '^Hint' | tee "$out"
              grep -qx 'ALL PROOFS CHECK' "$out"
            '';

            # each mistake server/test/deploy-mutants.sh makes in Deploy.bend
            # is caught by a law
            deploy-mutants = inBendOf checkSrc "check-deploy-mutants" [ pkgs.clang lean4 pkgs.perl ] ''
              bash server/test/deploy-mutants.sh > "$out" 2>&1 || { cat "$out"; exit 1; }
              cat "$out"
            '';

            # The rehearsal: a VM with PostgreSQL, nginx and two instances
            # (development mode), deploys v1 -> v2 -> v3bad -> v3 by switching
            # to each, under a GET of /api/products every 50 ms; every answer
            # must be 200, v3bad must be refused with v2 serving, and v3 must
            # drop V007's columns. The driver's script is Python (NixOS's test
            # driver has no other); what it checks is in Roll.bend and the
            # unit's journal.
            rehearsal = pkgs.testers.runNixOSTest {
              name = "directo-rehearsal";
              nodes.machine = { lib, ... }: {
                imports = [ self.nixosModules.default ];
                services.directo.profile = {
                  enable = true;
                  mode = "development";
                  serverName = "localhost";
                  ports = { nginx = 80; backend = 3002; backendB = 3012; };
                  packages.backend = backendBundleFirst;
                };
                # as on xty from the first deploy on: a configuration change
                # reloads nginx, never restarts it
                services.nginx.enableReload = true;
                environment.systemPackages = [ load pkgs.curl ];
                virtualisation.memorySize = 2048;
                virtualisation.cores = 2;
                specialisation = lib.mapAttrs (n: b: {
                  configuration.services.directo.profile.packages.backend = lib.mkForce b;
                }) { v2 = bundleV2; v3bad = bundleV3bad; v3 = bundleV3; };
              };
              testScript = ''
                def deploy(spec, ok):
                    log = "/tmp/load-%s.log" % spec
                    machine.succeed("systemd-run --unit=load-%s -p StandardOutput=file:%s directo-load http://127.0.0.1/api/products 50 100000" % (spec, log))
                    machine.wait_until_succeeds("[ $(wc -l < %s) -ge 20 ]" % log, timeout=300)
                    switch = "/run/booted-system/specialisation/%s/bin/switch-to-configuration test" % spec
                    if ok:
                        machine.succeed(switch)
                    else:
                        machine.fail(switch)
                    n = int(machine.succeed("wc -l < %s" % log))
                    machine.wait_until_succeeds("[ $(wc -l < %s) -ge %d ]" % (log, n + 20), timeout=300)
                    machine.succeed("systemctl stop load-%s" % spec)
                    print(machine.succeed("journalctl -u directo-roll -o cat --no-pager | tail -30"))
                    print(machine.succeed("echo nginx: $(journalctl -u nginx -o cat | grep -c 'no live upstreams' || true) no live upstreams, $(journalctl -u nginx -o cat | grep -c 'prematurely closed' || true) dropped mid-request, passed on"))
                    print(machine.succeed("echo %s: $(wc -l < %s) requests, $(grep -vcx 200 %s || true) not 200; sort %s | uniq -c" % (spec, log, log, log)))
                    machine.succeed("! grep -vqx 200 %s" % log)

                machine.wait_for_unit("directo-roll.service", timeout=900)
                machine.succeed("curl -sf http://127.0.0.1/api/products > /dev/null")
                machine.succeed("curl -sf http://127.0.0.1:3002/api/products > /dev/null")
                machine.succeed("curl -sf http://127.0.0.1:3012/api/products > /dev/null")

                deploy("v2", True)
                machine.succeed("grep -q v2 /var/lib/directo-roll/bundle")
                machine.succeed("psql -h 127.0.0.1 -U directo directo -tAc \"select 1 from information_schema.columns where table_name='products' and column_name='rehearsal'\" | grep -qx 1")

                deploy("v3bad", False)
                machine.succeed("journalctl -u directo-roll -o cat | grep -q 'refused: V009__unannounced.sql'")
                machine.succeed("grep -q v2 /var/lib/directo-roll/bundle")
                machine.succeed("psql -h 127.0.0.1 -U directo directo -tAc \"select count(*) from information_schema.columns where table_name='contact_messages' and column_name='phone'\" | grep -qx 1")

                deploy("v3", True)
                machine.succeed("grep -q v3 /var/lib/directo-roll/bundle")
                machine.succeed("psql -h 127.0.0.1 -U directo directo -tAc \"select count(*) from information_schema.columns where (table_name, column_name) in (('products','description'), ('users','picture'))\" | grep -qx 0")
              '';
            };

            # The first deploy, as production will take it: from one instance
            # of the Haskell backend (no directo-roll, the switch restarting
            # it) to two of the Bend one, under the same traffic; every answer
            # must be 200.
            rehearsal-first = pkgs.testers.runNixOSTest {
              name = "directo-rehearsal-first";
              nodes.machine = { lib, ... }: {
                imports = [ self.nixosModules.default ];
                services.directo.profile = {
                  enable = true;
                  mode = "development";
                  serverName = "localhost";
                  ports = { nginx = 80; backend = 3002; };
                  packages.backend = backendBundleHaskellSix;
                };
                # as on xty from the first deploy on: a configuration change
                # reloads nginx, never restarts it
                services.nginx.enableReload = true;
                environment.systemPackages = [ load pkgs.curl ];
                virtualisation.memorySize = 2048;
                virtualisation.cores = 2;
                specialisation.two.configuration.services.directo.profile = {
                  ports.backendB = 3012;
                  packages.backend = lib.mkForce backendBundleFirst;
                };
              };
              testScript = ''
                lf = "/tmp/load-two.log"
                machine.wait_for_unit("directo-backend.service", timeout=900)
                machine.wait_until_succeeds("curl -sf http://127.0.0.1/api/products > /dev/null", timeout=300)
                machine.succeed("systemd-run --unit=load-two -p StandardOutput=file:%s directo-load http://127.0.0.1/api/products 50 100000" % lf)
                machine.wait_until_succeeds("[ $(wc -l < %s) -ge 20 ]" % lf, timeout=300)
                machine.succeed("/run/booted-system/specialisation/two/bin/switch-to-configuration test")
                n = int(machine.succeed("wc -l < %s" % lf))
                machine.wait_until_succeeds("[ $(wc -l < %s) -ge %d ]" % (lf, n + 20), timeout=300)
                machine.succeed("systemctl stop load-two")
                print(machine.succeed("journalctl -u directo-roll -o cat --no-pager | tail -30"))
                print(machine.succeed("echo nginx: $(journalctl -u nginx -o cat | grep -c 'no live upstreams' || true) no live upstreams, $(journalctl -u nginx -o cat | grep -c 'prematurely closed' || true) dropped mid-request, passed on"))
                print(machine.succeed("echo two: $(wc -l < %s) requests, $(grep -vcx 200 %s || true) not 200; sort %s | uniq -c" % (lf, lf, lf)))
                machine.succeed("! grep -vqx 200 %s" % lf)
                machine.succeed("grep -q directo-backend-bundle /var/lib/directo-roll/bundle")
                machine.succeed("readlink -f /proc/$(systemctl show -p MainPID --value directo-backend)/exe | grep -q '/nix/store/[^/]*-directo-backend-bundle/'")
                machine.succeed("readlink -f /proc/$(systemctl show -p MainPID --value directo-backend-b)/exe | grep -q '/nix/store/[^/]*-directo-backend-bundle/'")
              '';
            };

            # The first deploy in production mode, as xty runs directo: the
            # Haskell backend from an EnvironmentFile whose DATABASE_URL has a
            # password (a postgres:// URL to localhost, as on xty), password
            # auth (md5), DynamicUser, the hardening and the admin hash as a
            # credential; nginx's reload off, as on xty today. Two switches:
            # `reload` turns nginx's reload on (what it costs is printed, not
            # required: nginx restarts once), then `two` is the Bend deploy,
            # every answer 200 and nginx not restarted. The password has the
            # characters a URL must encode and a passfile must escape. No ACME
            # in a VM: the vhost serves plain HTTP (xty's TLS is not under
            # test).
            rehearsal-prod = let
              pw = "p@ss:w/rd%x\\y";
              pwUrl = "p%40ss%3Aw%2Frd%25x%5Cy";
              # the development admin password "directo" (Auth.bend, Auth.hs)
              adminHash = "$2y$12$8Fw/.JkkuhQNEN7xrWb2nuPfI2cher80HNMRmfpiYNasbFQppl1aK";
            in pkgs.testers.runNixOSTest {
              name = "directo-rehearsal-prod";
              nodes.machine = { lib, ... }: {
                imports = [ self.nixosModules.default inputs.agenix.nixosModules.default ];
                services.directo.profile = {
                  enable = true;
                  mode = "production";
                  serverName = "directo.test";
                  ports = { nginx = 80; backend = 3002; };
                  packages.backend = backendBundleHaskellSix;
                  acmeEmail = "test@directo.test";
                  secrets = {
                    dbPasswordFile        = "/etc/directo-test/db-password";
                    backendEnvFile        = "/etc/directo-test/backend-env";
                    adminPasswordHashFile = "/etc/directo-test/admin-hash";
                  };
                };
                environment.etc."directo-test/db-password" = { text = pw; mode = "0400"; user = "postgres"; group = "postgres"; };
                environment.etc."directo-test/backend-env" = { text = "DATABASE_URL=postgres://directo:${pwUrl}@localhost:5432/directo\n"; mode = "0400"; };
                environment.etc."directo-test/admin-hash" = { text = adminHash; mode = "0400"; };
                services.nginx.virtualHosts."directo.test" = {
                  enableACME = lib.mkForce false;
                  forceSSL   = lib.mkForce false;
                  listen     = lib.mkForce [ { addr = "0.0.0.0"; port = 80; } ];
                };
                networking.hosts."127.0.0.1" = [ "directo.test" ];
                environment.systemPackages = [ load pkgs.curl ];
                virtualisation.memorySize = 2048;
                virtualisation.cores = 2;
                specialisation.reload.configuration = {
                  services.nginx.enableReload = true;
                };
                specialisation.two.configuration = {
                  services.nginx.enableReload = true;
                  services.directo.profile = {
                    ports.backendB = 3012;
                    packages.backend = lib.mkForce backendBundleFirst;
                  };
                };
                # the deploy after it, as xty takes it: this release, V007 run
                # (announced by the first Bend release, which holds it)
                specialisation.prune.configuration = {
                  services.nginx.enableReload = true;
                  services.directo.profile = {
                    ports.backendB = 3012;
                    packages.backend = lib.mkForce backendBundle;
                  };
                };
              };
              testScript = ''
                login = "curl -sf -o /dev/null -X POST -H 'Content-Type: application/json' -d '{\"lrPassword\":\"directo\"}' http://127.0.0.1:%d/api/admin/login"
                nginx_pid = lambda: machine.succeed("systemctl show -p MainPID --value nginx").strip()
                def under_load(name, spec):
                    lf = "/tmp/load-%s.log" % name
                    machine.succeed("systemd-run --unit=load-%s -p StandardOutput=file:%s directo-load http://127.0.0.1/api/products 50 100000" % (name, lf))
                    machine.wait_until_succeeds("[ $(wc -l < %s) -ge 20 ]" % lf, timeout=300)
                    before = nginx_pid()
                    machine.succeed("/run/booted-system/specialisation/%s/bin/switch-to-configuration test" % spec)
                    n = int(machine.succeed("wc -l < %s" % lf))
                    machine.wait_until_succeeds("[ $(wc -l < %s) -ge %d ]" % (lf, n + 20), timeout=300)
                    machine.succeed("systemctl stop load-%s" % name)
                    after = nginx_pid()
                    print(machine.succeed("echo %s: $(wc -l < %s) requests, $(grep -vcx 200 %s || true) not 200, nginx %s; sort %s | uniq -c" % (name, lf, lf, "restarted" if before != after else "not restarted", lf)))
                    return lf, before != after

                machine.wait_for_unit("directo-backend.service", timeout=900)
                machine.wait_until_succeeds("curl -sf http://127.0.0.1/api/products > /dev/null", timeout=300)
                machine.succeed(login % 80)

                # nginx's reload turned on: what xty pays once
                under_load("reload", "reload")
                machine.succeed("curl -sf http://127.0.0.1/api/products > /dev/null")

                # the Bend deploy: no answer lost, nginx reloaded only
                lf, restarted = under_load("two", "two")
                print(machine.succeed("journalctl -u directo-roll -o cat --no-pager | tail -30"))
                machine.succeed("! grep -vqx 200 %s" % lf)
                assert not restarted, "the Bend deploy restarted nginx"
                machine.succeed("readlink -f /proc/$(systemctl show -p MainPID --value directo-backend)/exe | grep -q '/nix/store/[^/]*-directo-backend-bundle/'")
                machine.succeed("readlink -f /proc/$(systemctl show -p MainPID --value directo-backend-b)/exe | grep -q '/nix/store/[^/]*-directo-backend-bundle/'")
                # each instance signs the admin in with the credential's hash
                machine.succeed(login % 3002)
                machine.succeed(login % 3012)
                machine.succeed(login % 80)

                # V007, in the release after the first Bend one: the gate lets
                # it through (the release running holds it), it drops its two
                # columns, and no answer is lost
                cols = "runuser -u postgres -- psql directo -tAc \"select count(*) from information_schema.columns where (table_name, column_name) in (('products','description'), ('users','picture'))\""
                machine.succeed("%s | grep -qx 2" % cols)
                lf, restarted = under_load("prune", "prune")
                print(machine.succeed("journalctl -u directo-roll -o cat --no-pager | tail -30"))
                machine.succeed("! grep -vqx 200 %s" % lf)
                assert not restarted, "the V007 deploy restarted nginx"
                machine.succeed("%s | grep -qx 0" % cols)
                machine.succeed(login % 80)
                # the password went to each unit's passfile, never to a log
                print(machine.succeed("stat -c '%a %U %n' /run/directo-backend/pgpass /run/directo-backend-b/pgpass"))
                machine.succeed("! journalctl -o cat --no-pager | grep -qF 'rd%x'")
                machine.succeed("! journalctl -o cat --no-pager | grep -qF 'p%40ss'")
              '';
            };

            # the laws catch each mistake server/test/mutants.sh makes
            mutants = inBendCheck "mutants" ''
              bash server/test/mutants.sh > "$out" 2>&1 || { cat "$out"; exit 1; }
              cat "$out"
            '';

            # directo-migrate in Bend against the Haskell one, on a throwaway
            # PostgreSQL in the build's temp dir
            migrate = inBendCheck "migrate" ''
              bash server/test/migrate.sh ${backendBundle}/bin/directo-migrate ${backendBundleHaskell} 2>&1 | tee "$out"
            '';

            # every route of the Bend backend against the Servant one, on the
            # same requests, on a throwaway PostgreSQL in the build's temp dir
            compare = inBendCheck "compare" ''
              bash server/test/compare.sh ${backendBundle}/bin/directo-backend ${backendBundleHaskell} 2>&1 | tee "$out"
            '';

            # the NixOS module, evaluated with its defaults (development and
            # production): the services run the Bend bundle and serve the Bend
            # pages
            module = let
              eval = mode: (nixpkgs.lib.nixosSystem {
                inherit system;
                modules = [
                  self.nixosModules.default
                  inputs.agenix.nixosModules.default
                  {
                    services.directo.profile = {
                      enable = true;
                      inherit mode;
                      serverName = "directo.example";
                      ports = { nginx = 8085; backend = 3002; };
                    };
                    boot.isContainer = true;
                    system.stateVersion = "25.05";
                  }
                ];
              }).config;
              show = mode: let c = eval mode; s = c.systemd.services; vh = c.services.nginx.virtualHosts."directo.example"; in {
                inherit mode;
                migrate = toString s.directo-migrate.serviceConfig.ExecStart;
                backend = toString s.directo-backend.serviceConfig.ExecStart;
                migrateEnv = s.directo-migrate.environment;
                backendEnv = s.directo-backend.environment;
                migrateRuntime = s.directo-migrate.serviceConfig.RuntimeDirectory;
                backendRuntime = s.directo-backend.serviceConfig.RuntimeDirectory;
                backendMemoryMax = s.directo-backend.serviceConfig.MemoryMax;
                backendTasksMax = s.directo-backend.serviceConfig.TasksMax;
                etagOff = lib.hasInfix "etag off;" (vh.extraConfig or "");
                nosniff = lib.hasInfix "X-Content-Type-Options nosniff" (vh.extraConfig or "");
                root = toString vh.root;
              };
              shown = map show [ "development" "production" ];
              want = [ "${backendBundle}/bin/directo-migrate" "${backendBundle}/bin/directo-backend" "${website}" ];
              ok = lib.all (m: m.migrate == lib.elemAt want 0 && m.backend == lib.elemAt want 1 && m.root == lib.elemAt want 2
                && m.backendMemoryMax == "256M" && m.backendTasksMax == 128 && m.etagOff && m.nosniff) shown;
            in
              assert lib.assertMsg ok "the module's services do not run the Bend bundle and pages: ${builtins.toJSON shown}";
              pkgs.writeText "directo-module.json" (builtins.toJSON shown);
          };
        };
    };
}
