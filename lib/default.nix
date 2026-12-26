# Copyright (C) 2026 Alvise Vitturi
# SPDX-License-Identifier: LGPL-3.0-or-later
#
# The skills of a repository: its own, in .agents/skills, and those it takes from others.
#
#   skills = taccuino.lib.compose pkgs {
#     root = ./.;
#     from.law-first = sinopia.lib.skills.law-first;
#     from.pdf = { src = "${other}/skills/pdf"; fields = [ "allowed-tools" ]; };
#   };
#
# gives { program, check, external, taccuino }: what writes the external ones in the repository,
# what says they are there as flake.lock has them, the folder with them, and the tool under these.
# It takes the pkgs of the caller, so it is of whatever system they are.
pkgs:
{
  root,
  # NAME = the folder of a skill, or { src; fields; }: the fields of its frontmatter that are let,
  # beside those that only describe it.
  from ? { },
  # The other folders where an agent looks: each has a link to every skill.
  links ? [ ".claude/skills" ],
}:
let
  inherit (pkgs) lib;

  taccuino = pkgs.writeShellApplication {
    name = "taccuino";
    runtimeInputs = [ pkgs.coreutils pkgs.findutils pkgs.gawk pkgs.gnugrep pkgs.jq pkgs.yq ];
    text = builtins.readFile ./taccuino.sh;
  };

  isName = name: builtins.match "[a-z0-9]+(-[a-z0-9]+)*" name != null && lib.stringLength name <= 64;
  wrong = lib.filter (name: !isName name) (lib.attrNames from);

  # A flake and a derivation are sets too, and have no `fields' to say.
  said = skill: if lib.isAttrs skill && !(skill ? outPath) then { fields = [ ]; } // skill else { src = skill; fields = [ ]; };
  unsaid = lib.filter (name: !lib.isList (said from.${name}).fields) (lib.attrNames from);

  external =
    assert lib.assertMsg (wrong == [ ])
      "taccuino: ${toString wrong}: a skill is named with small letters, numbers and single hyphens, 64 at most";
    assert lib.assertMsg (unsaid == [ ])
      "taccuino: ${toString unsaid}: fields is a list, of the fields you let it have";
    pkgs.runCommand "external-skills" { nativeBuildInputs = [ taccuino ]; } ''
      mkdir -p $out
      ${lib.concatStrings (lib.mapAttrsToList (name: skill: ''
        taccuino take ${lib.escapeShellArgs [ name "${(said skill).src}" (builtins.toJSON (said skill).fields) ]} $out
      '') from)}
    '';

  # Only what is looked at: the rest of the repository changes, and this is not built again.
  here = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions (map (dir: lib.fileset.maybeMissing (root + "/${dir}")) ([ ".agents" ] ++ links));
  };
in
{
  inherit external taccuino;

  # nix run .#skills, where flake.nix is.
  program = pkgs.writeShellScriptBin "skills" ''
    exec ${lib.getExe taccuino} write ${external} ${lib.escapeShellArgs links}
  '';

  check = pkgs.runCommand "skills-check" { nativeBuildInputs = [ taccuino ]; } ''
    taccuino check ${here} ${external} ${lib.escapeShellArgs links}
    touch $out
  '';
}
