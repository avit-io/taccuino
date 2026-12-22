{
  description = "The laws of Taccuino and its site, with the nixpkgs they need";

  inputs.taccuino.url = "path:..";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  # Ocra, the visual language of avit-io, for the colours of the site. As source, without
  # evaluating its flake.
  inputs.ocra = { url = "github:avit-io/ocra"; flake = false; };

  outputs = { self, nixpkgs, taccuino, ocra }:
    let
      inherit (nixpkgs) lib;
      forAll = f: lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (system: f nixpkgs.legacyPackages.${system});

      # A repository with a skill of its own, prova, and one it takes, saluto.
      example = pkgs: taccuino.lib.compose pkgs {
        root = ./cantiere;
        from.saluto = ./fonte/saluto;
      };

      # The guide (guida/), a page a chapter, with Org's own HTML export, in the colours of Ocra.
      site = pkgs: pkgs.runCommand "taccuino-site" { nativeBuildInputs = [ pkgs.emacs-nox ]; } ''
        export HOME=$TMPDIR
        cp -r ${taccuino} src && chmod -R u+w src && cd src
        emacs --batch -Q -l tools/sito.el -f taccuino-sito-build
        emacs --batch -Q -L ${ocra}/lisp -l ocra -f ocra-batch css > _build/taccuino/ocra.css
        # A page that another one links to is there.
        cd _build/taccuino
        for page in $(grep -ohE 'href="[^":#]+\.html' ./*.html | cut -d'"' -f2 | sort -u); do
          [ -f "$page" ] || { echo "a link to $page, which is not there" >&2; exit 1; }
        done
        cp -r . $out
      '';
      fails = value: !(builtins.tryEval value).success;
    in
    {
      packages = forAll (pkgs: {
        skills = (example pkgs).program;
        # nix build ./test#site → the guide as a site (https://avit-io.github.io/taccuino/)
        site = site pkgs;
      });

      checks = forAll (pkgs: {
        laws = pkgs.runCommand "taccuino-laws" { nativeBuildInputs = [ pkgs.bash ]; } ''
          bash ${./laws.sh} ${lib.getExe (example pkgs).taccuino}
          touch $out
        '';

        example = (example pkgs).check;

        site = site pkgs;

        # Seen by evaluation alone.
        names =
          assert lib.all (name: fails (taccuino.lib.compose pkgs { root = ./cantiere; from.${name} = ./fonte/saluto; }).external.drvPath)
            [ "Upper" "two--hyphens" "-first" "last-" "a/b" ".." (lib.concatStrings (lib.genList (_: "a") 65)) ];
          pkgs.writeText "names" "";
      });
    };
}
