{
  description = "Taccuino: the skills of a repository, its own and those it takes from others, by flake";

  # No inputs: who takes it gives its own pkgs, and has one node more in its lock. The laws and the
  # site need nixpkgs, and have a flake of their own, test/.
  outputs = { self }: {
    lib.compose = import ./lib;
  };
}
