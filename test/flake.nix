# Copyright (C) 2026 Alvise Vitturi
# SPDX-License-Identifier: LGPL-3.0-or-later
{
  description = "The laws of Taccuino and its site, with the nixpkgs they need";

  inputs.taccuino.url = "path:..";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  # Ocra, the visual language of avit-io, which writes the site. As source, without evaluating
  # its flake.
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

      # The guide (guida/), a page a chapter, as Ocra writes a folder of Org.
      site = pkgs: import "${ocra}/nix/libro.nix" pkgs { name = "taccuino"; src = "${taccuino}/guida"; };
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

        # Nor is there a way to let a skill have every field, without naming them.
        fields =
          let taken = fields: (taccuino.lib.compose pkgs { root = ./cantiere; from.saluto = { src = ./fonte/saluto; inherit fields; }; }).external.drvPath; in
          assert !fails (taken [ "allowed-tools" ]);
          assert lib.all (fields: fails (taken fields)) [ null "allowed-tools" true ];
          pkgs.writeText "fields" "";
      });
    };
}
