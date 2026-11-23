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
  };

  outputs = inputs@{ self, nixpkgs, flake-parts, haskell-flake, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [ haskell-flake.flakeModule ];

      flake.nixosModules.default = import ./nixosModules/default.nix inputs.self;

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

          # The pinned Bend, from bend-frp (telemetry off; `--verdict` works
          # with Lean 4.34.0 in PATH, bend-frp's lean4)
          bend = inputs.bend-frp.packages.${system}.bend;
          lean4 = inputs.bend-frp.packages.${system}.lean4;

          # What the Bend builds see: this repo's Bend halves, with bend-frp
          # and the libraries beside it as their imports expect
          # (../../bend-frp/, ../../bend-NAME/). The checks see the tests and
          # probes too; the builds do not (a test or a README changed rebuilds
          # nothing).
          checkFiles = lib.fileset.unions [ ./server ./shared ./web ./backend/migrations ];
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
              for f in server/{Aeson,Api,Auth,Conn,Db,Http,Md5,OAuth,Pay,Pg,PROOF,Req,Util}.bend shared/{Int,Types}.bend \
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
              show = mode: let c = eval mode; s = c.systemd.services; in {
                inherit mode;
                migrate = toString s.directo-migrate.serviceConfig.ExecStart;
                backend = toString s.directo-backend.serviceConfig.ExecStart;
                migrateEnv = s.directo-migrate.environment;
                backendEnv = s.directo-backend.environment;
                migrateRuntime = s.directo-migrate.serviceConfig.RuntimeDirectory;
                backendRuntime = s.directo-backend.serviceConfig.RuntimeDirectory;
                root = toString c.services.nginx.virtualHosts."directo.example".root;
              };
              shown = map show [ "development" "production" ];
              want = [ "${backendBundle}/bin/directo-migrate" "${backendBundle}/bin/directo-backend" "${website}" ];
              ok = lib.all (m: m.migrate == lib.elemAt want 0 && m.backend == lib.elemAt want 1 && m.root == lib.elemAt want 2) shown;
            in
              assert lib.assertMsg ok "the module's services do not run the Bend bundle and pages: ${builtins.toJSON shown}";
              pkgs.writeText "directo-module.json" (builtins.toJSON shown);
          };
        };
    };
}
