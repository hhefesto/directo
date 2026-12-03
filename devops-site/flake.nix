{
  description = "directo-devops.hhefesto.dev: directo's infrastructure (terranix, OpenTofu, NixOS, a Bend spec), for Flox's Infrastructure & Operations team, as a bend-frp page";

  # bend-frp brings the pinned Bend (2.0.39, with BendTT for --verdict) and
  # the web layer the page is written in
  inputs.bend-frp.url = "github:hhefesto/bend-frp";
  inputs.nixpkgs.follows = "bend-frp/nixpkgs";

  outputs =
    { self, nixpkgs, bend-frp }:
    let
      systems = [ "x86_64-linux" ];
      each = f: nixpkgs.lib.genAttrs systems (system: f system nixpkgs.legacyPackages.${system});
      fs = nixpkgs.lib.fileset;
      src = fs.toSource {
        root = ./.;
        fileset = fs.unions [
          ./Nav.bend
          ./Doc.bend
          ./Deck.bend
          ./LawCode.bend
          ./Render.bend
          ./Claims.bend
          ./LAWS.bend
          ./PROOF.bend
          ./proof
          ./web/App.bend
          ./web/index.html
        ];
      };
      # run `script` in a writable copy of the source, bend-frp beside it
      # (the .bend files import ./bend-frp/Web.bend) and bend on PATH
      inSource =
        pkgs: name: script:
        pkgs.runCommandCC "directo-devops-site-${name}"
          { nativeBuildInputs = [ bend-frp.packages.${pkgs.stdenv.hostPlatform.system}.bend ]; }
          ''
            export HOME=$TMPDIR BEND_NO_TELEMETRY=1
            cp -r ${src} w
            chmod -R u+w w
            cd w
            cp -r ${bend-frp} bend-frp
            chmod -R u+w bend-frp
            ${script}
          '';
    in
    {
      packages = each (
        system: pkgs: rec {
          # the site: index.html with the whole deck already in it as HTML
          # (Render.bend, bend-frp's W.render), for a reader with no script,
          # and the page's script (web/App.bend and bend-frp, compiled to
          # JavaScript), which replaces it with the deck it runs
          www = inSource pkgs "www" ''
            bend Render.bend > deck.html
            grep -q 'declared in Nix and proven in Bend' deck.html
            sed -e '/<!--ssr-->/{r deck.html' -e 'd}' web/index.html > index.html
            mv index.html web/index.html
            bend web/index.html -o $out
            grep -q 'declared in Nix and proven in Bend' $out/index.html
          '';
          # every claim, table and card with its kind and source, one per line
          claims = inSource pkgs "claims" ''
            bend Claims.bend > $out
          '';
          default = www;
        }
      );

      checks = each (
        system: pkgs: {
          # the laws hold: Bend's checker, then BendTT's kernel
          proofs = inSource pkgs "proofs" ''
            bend PROOF.bend --verdict 2>&1 | tee $out
            grep -q 'ALL PROOFS CHECK' $out
          '';
          # every module checks
          modules = inSource pkgs "modules" ''
            for f in Nav.bend Doc.bend LawCode.bend Deck.bend web/App.bend Render.bend Claims.bend; do
              echo "== $f"
              bend $f --check-only 2>&1 | tee log
              grep -q 'ALL PROOFS CHECK' log
              cat log >> $out
            done
          '';
          # LawCode.bend (each law's code, slides 11-13) is what lawcode.sh
          # makes from directo's sources now: else rerun it and commit
          lawcode = pkgs.runCommand "directo-devops-site-lawcode" { } ''
            mkdir -p r/spec r/server r/ops/backup
            cp ${../spec/LAWS.bend} r/spec/LAWS.bend
            cp ${../spec/Model.bend} r/spec/Model.bend
            cp ${../server/DEPLOY.bend} r/server/DEPLOY.bend
            cp ${../server/Deploy.bend} r/server/Deploy.bend
            cp ${../ops/backup/directo-backup.bend} r/ops/backup/directo-backup.bend
            cp ${./lawcode.sh} lawcode.sh
            cp ${./lawcode.awk} lawcode.awk
            bash lawcode.sh r > LawCode.bend
            diff -u ${./LawCode.bend} LawCode.bend \
              || { echo "LawCode.bend is out of date: run ./lawcode.sh > LawCode.bend"; exit 1; }
            touch $out
          '';
          inherit (self.packages.${system}) www;
        }
      );
    };
}
