{ nixpkgs, nix-ros-overlay }:

let
  forPkgs = pkgs: import ./lib.nix { inherit pkgs; };
in
{
  inherit forPkgs;

  # Convenience constructor for flakes that want a ready-to-use nixpkgs import.
  pkgsFor = system: import nixpkgs {
    inherit system;
    overlays = [ nix-ros-overlay.overlays.default ];
  };

  # Convenience constructor for flake outputs.
  forSystem = system: forPkgs (import nixpkgs {
    inherit system;
    overlays = [ nix-ros-overlay.overlays.default ];
  });
}
