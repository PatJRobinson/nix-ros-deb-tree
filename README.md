# nix-ros-deb-tree

A small flake library for exposing ROS Debian **binary** packages inside a
`nix-ros-overlay` ROS package scope, for example as
`pkgs.rosPackages.humble.my-vendor-msgs`.

This is intended for vendor `.deb` files or internal ROS Debian packages where
you do not have the source package available as a normal `buildRosPackage` build.
If you have source, prefer `buildRosPackage` directly.

## What it gives you

- `lib.forSystem system` — imports nixpkgs with `nix-ros-overlay` applied.
- `mkDebRosPackage` — converts one `.deb` into a Nix derivation.
- `mkDebRosOverlay` — extends `pkgs.rosPackages.<distro>` with a package tree.
- `mkDebRosScope` — the raw function for `overrideScope'` users.

## Minimal use

```nix
let
  rosDistro = "humble";
  debOverlay = (nix-ros-deb-tree.lib.forSystem system).mkDebRosOverlay {
    inherit rosDistro;
    packages.my-vendor-msgs = {
      debianName = "ros-humble-my-vendor-msgs";
      version = "1.2.3-1jammy";
      deb = pkgs.fetchurl {
        url = "https://example.invalid/ros-humble-my-vendor-msgs_1.2.3-1jammy_amd64.deb";
        hash = "sha256-...";
      };
      depends = [ "ros-humble-std-msgs" "ros-humble-rclcpp" ];
    };
  };

  pkgs = import nixpkgs {
    inherit system;
    overlays = [ nix-ros-overlay.overlays.default debOverlay ];
  };
in
pkgs.rosPackages.humble.my-vendor-msgs
```

## Notes and limitations

This does not magically rebuild Ubuntu binaries against Nix libraries. It
extracts the `.deb`, keeps the `/opt/ros/<distro>` layout, runs shebang patching,
and optionally runs `autoPatchelfHook`. Pure Python/message packages are usually
the easiest. Native C++ packages may need `extraAutoPatchelfLibs`, runtime wrapper
fixups, or a source-based `buildRosPackage` port.

Dependency parsing from a `.deb` control file cannot reliably drive Nix evaluation
because dependency derivations must be known before the build starts. Pass
`depends` explicitly, using either Debian package names such as
`ros-humble-rclcpp` or derivations.
