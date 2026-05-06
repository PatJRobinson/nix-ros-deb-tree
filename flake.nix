{
  description = "Convert ROS Debian binary packages into nix-ros-overlay-compatible package scopes";

  inputs = {
    nix-ros-overlay.url = "github:lopsided98/nix-ros-overlay/master";
    nixpkgs.follows = "nix-ros-overlay/nixpkgs";
    flake-utils.follows = "nix-ros-overlay/flake-utils";
  };

  outputs = { self, nixpkgs, nix-ros-overlay, flake-utils }:
    let
      systems = flake-utils.lib.defaultSystems;
    in
    {
      lib = import ./lib { inherit nixpkgs nix-ros-overlay; };
      overlays.default = import ./overlay.nix { inherit self; };
      templates.default = {
        path = ./examples;
        description = "Example nix-ros-deb-tree consumer flake";
      };
    }
    // flake-utils.lib.eachSystem systems (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ nix-ros-overlay.overlays.default ];
        };
      in
      {
        formatter = pkgs.nixpkgs-fmt;
        checks.lib-evals = pkgs.runCommand "nix-ros-deb-tree-lib-evals" {} ''
          ${pkgs.nix}/bin/nix-instantiate --eval ${./tests.nix} >/dev/null
          touch $out
        '';
      });
}
