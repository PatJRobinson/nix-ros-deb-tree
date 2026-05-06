{pkgs}: let
  inherit (pkgs) lib;

  # ROS Debian names are usually ros-<distro>-foo-bar, while nix-ros-overlay
  # package attrs are usually foo-bar. This normalises the common case.
  stripRosDebPrefix = rosDistro: name:
    lib.removePrefix "ros-${rosDistro}-" name;

  # Best-effort mapping from Debian dependency names to nix-ros-overlay attrs.
  # You can override every dependency explicitly by passing `depends`.
  debNameToRosAttr = rosDistro: name: let
    withoutVersion = builtins.head (lib.splitString " " name);
    clean = lib.removePrefix "ros-${rosDistro}-" withoutVersion;
  in
    clean;

  resolveDep = rosDistro: rosFinal: dep:
    if lib.isDerivation dep
    then dep
    else if lib.isString dep
    then rosFinal.${debNameToRosAttr rosDistro dep}
        or pkgs.${dep}
        or (throw "Could not resolve ROS Debian dependency '${dep}'. Pass it as a derivation or add a package with that attr name.")
    else throw "Dependency must be a string or derivation: ${builtins.toJSON dep}";

  mkDebRosPackage = {
    rosDistro,
    deb,
    python ? pkgs.python310,
    debianName ? null,
    pname ?
      stripRosDebPrefix rosDistro (
        if debianName != null
        then debianName
        else baseNameOf (toString deb)
      ),
    version ? "0-unknown",
    depends ? [],
    nativeBuildInputs ? [],
    buildInputs ? [],
    propagatedBuildInputs ? [],
    meta ? {},
    postInstall ? "",
    autoPatchelf ? true,
    extraAutoPatchelfLibs ? [],
    rosFinal ? null,
  }: let
    resolvedRosFinal =
      if rosFinal == null
      then pkgs.rosPackages.${rosDistro}
      else rosFinal;
    resolvedDeps = map (resolveDep rosDistro resolvedRosFinal) depends;
  in
    pkgs.stdenv.mkDerivation {
      inherit pname version;
      src = deb;

      nativeBuildInputs =
        [pkgs.dpkg pkgs.makeWrapper]
        ++ lib.optional autoPatchelf pkgs.autoPatchelfHook
        ++ nativeBuildInputs;

      buildInputs = buildInputs ++ extraAutoPatchelfLibs ++ resolvedDeps ++ [python];
      propagatedBuildInputs = propagatedBuildInputs ++ resolvedDeps;

      unpackPhase = ''
        runHook preUnpack
        mkdir deb-root deb-control
        dpkg-deb -x "$src" deb-root
        dpkg-deb -e "$src" deb-control || true
        runHook postUnpack
      '';

      installPhase = ''
        runHook preInstall
        mkdir -p "$out"
        cp -a deb-root/. "$out"/

        # Debian ROS binary packages install into /opt/ros/<distro>.
        # nix-ros-overlay packages should expose that ROS prefix directly at $out.
        if [ -d "$out/opt/ros/${rosDistro}" ]; then
          shopt -s dotglob nullglob
          mv "$out/opt/ros/${rosDistro}"/* "$out"/
          shopt -u dotglob nullglob
          rm -rf "$out/opt"
        fi

        mkdir -p "$out/nix-support"
        echo "${rosDistro}" > "$out/nix-support/ros-distro"
        echo "${pname}" > "$out/nix-support/ros-package-name"

        if [ -d "$out/bin" ]; then
          for f in "$out/bin"/*; do
            [ -f "$f" ] && patchShebangs "$f" || true
          done
        fi

        if [ -d "$out/lib" ]; then
          find "$out/lib" -type f -perm -0100 | while read -r f; do
            patchShebangs "$f" || true
          done
        fi

        ${postInstall}
        runHook postInstall
      '';

      dontConfigure = true;
      dontBuild = true;

      passthru = {
        inherit rosDistro debianName;
        rosPackageName = pname;
        isRosDebianBinaryPackage = true;
      };

      meta =
        {
          description = "ROS Debian binary package ${pname} converted for nix-ros-overlay";
          platforms = lib.platforms.linux;
        }
        // meta;
    };

  # Extend pkgs.rosPackages.<rosDistro> with a tree of .deb-backed packages.
  # The returned value is an overlay suitable for nixpkgs overlays = [ ... ].
  mkDebRosOverlay = {
    rosDistro,
    packages,
  }: final: prev: let
    extendDistro = rosSelf: rosSuper:
      lib.mapAttrs
      (attrName: spec:
        mkDebRosPackage (spec
          // {
            inherit rosDistro;
            pname = spec.pname or attrName;
            rosFinal = rosSelf;
          }))
      packages;
  in {
    rosPackages =
      prev.rosPackages
      // {
        ${rosDistro} = prev.rosPackages.${rosDistro}.overrideScope extendDistro;
      };
  };

  # Build just the attrset for use inside an existing rosPackages.<distro>.overrideScope'.
  mkDebRosScope = {
    rosDistro,
    packages,
  }: rosSelf: rosSuper:
    lib.mapAttrs
    (attrName: spec:
      mkDebRosPackage (spec
        // {
          inherit rosDistro;
          pname = spec.pname or attrName;
          rosFinal = rosSelf;
        }))
    packages;
in {
  inherit mkDebRosPackage mkDebRosOverlay mkDebRosScope stripRosDebPrefix debNameToRosAttr;
}
