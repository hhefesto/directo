{
  description = "directo — tienda de refacciones (Reflex-DOM frontends + Servant backend)";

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

    # Infrastructure tooling (OpenTofu and its providers, nixos-anywhere,
    # deploy-rs, Bend) comes from a newer nixpkgs than the app, so the app's
    # nixpkgs does not move.  See infra/README.md.
    nixpkgs-infra.url = "github:NixOS/nixpkgs/nixos-unstable";
    terranix = {
      url = "github:terranix/terranix";
      inputs.nixpkgs.follows = "nixpkgs-infra";
      inputs.flake-parts.follows = "flake-parts";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs-infra";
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

      perSystem = { self', system, pkgs, lib, config, ... }:
        let
          ghcVer = "ghc910";

          # GHC's native JS backend via the javascript-unknown-ghcjs target.
          jsPkgs = pkgs.pkgsCross.ghcjs.haskell.packages.${ghcVer};

          directoSharedJs   = jsPkgs.callCabal2nix "directo-shared" ./shared {};
          directoFrontendJs = (jsPkgs.callCabal2nix "directo-frontend" ./frontend {
            directo-shared = directoSharedJs;
          }).overrideAttrs (_: { dontStrip = true; });

          staticAssets = builtins.path {
            name = "directo-static";
            path = ./frontend/static;
          };

          # Client SPA at /, admin SPA at /admin/.
          website = pkgs.runCommand "directo-website" {
            nativeBuildInputs = [ pkgs.rsync ];
          } ''
            mkdir -p "$out/static" "$out/admin"
            copy_jsexe () {
              local exe="$1" dest="$2"
              local jsexe="${directoFrontendJs}/bin/$exe.jsexe"
              if [ -d "$jsexe" ]; then
                cp -r "$jsexe"/. "$dest/"
              else
                echo "missing $jsexe" >&2; exit 1
              fi
            }
            copy_jsexe directo-client "$out"
            copy_jsexe directo-admin  "$out/admin"
            rsync -r --no-perms --chmod=Du+rwx,Fu+rw \
              ${staticAssets}/ "$out/static/"
            install -m644 ${./index.html}       "$out/index.html"
            install -m644 ${./admin-index.html} "$out/admin/index.html"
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

          packages.directo-frontend = directoFrontendJs;
          packages.website          = website;
          packages.default          = website;

          packages.directo-backend-bundle = pkgs.runCommand "directo-backend-bundle" {} ''
            mkdir -p "$out/bin" "$out/share/directo/migrations"
            cp -r ${self'.packages.directo-backend}/bin/. "$out/bin/"
            cp ${./backend/migrations}/*.sql "$out/share/directo/migrations/"
          '';

          devShells.default = pkgs.mkShell {
            inputsFrom = [ config.haskellProjects.default.outputs.devShell ];
            packages = [
              inputs.agenix.packages.${system}.default
              pkgs.postgresql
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
            website        = self'.packages.website;
            backend-bundle = self'.packages.directo-backend-bundle;
          };
        };
    };
}
