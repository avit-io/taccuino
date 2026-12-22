{
  description = "The laws of Taccuino, with a nixpkgs to run them";

  inputs.taccuino.url = "path:..";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { self, nixpkgs, taccuino }:
    let
      inherit (nixpkgs) lib;
      forAll = f: lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (system: f nixpkgs.legacyPackages.${system});

      # A repository with a skill of its own, prova, and one it takes, saluto.
      example = pkgs: taccuino.lib.compose pkgs {
        root = ./cantiere;
        from.saluto = ./fonte/saluto;
      };
      fails = value: !(builtins.tryEval value).success;
    in
    {
      packages = forAll (pkgs: { skills = (example pkgs).program; });

      checks = forAll (pkgs: {
        laws = pkgs.runCommand "taccuino-laws" { nativeBuildInputs = [ pkgs.bash ]; } ''
          bash ${./laws.sh} ${lib.getExe (example pkgs).taccuino}
          touch $out
        '';

        example = (example pkgs).check;

        # Seen by evaluation alone.
        names =
          assert lib.all (name: fails (taccuino.lib.compose pkgs { root = ./cantiere; from.${name} = ./fonte/saluto; }).external.drvPath)
            [ "Upper" "two--hyphens" "-first" "last-" "a/b" ".." (lib.concatStrings (lib.genList (_: "a") 65)) ];
          pkgs.writeText "names" "";
      });
    };
}
