let
  libset = import ./lib {
    nixpkgs = <nixpkgs>;
    nix-ros-overlay = null;
  };
in
{
  hasForPkgs = builtins.hasAttr "forPkgs" libset;
}
