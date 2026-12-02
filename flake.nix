{
  description = "Terminal AM/FM radio receiver for RTL-SDR dongles";

  inputs = {
    # Zig 0.17 is only in unstable so far.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Only what the build reads. Keeps zig-pkg/, .zig-cache/, zig-out/
      # and the test recordings out of the store.
      localSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./build.zig
          ./build.zig.zon
          ./src
          ./vendor
        ];
      };

      # The Tracy client compiled into -Denable_ztracy=true builds lives in
      # vendor/ztracy/libs/tracy. The GUI refuses clients with a different
      # protocol version, so the client must be the same release as pkgs.tracy.
      vendoredTracyVersion =
        let
          lines = lib.splitString "\n" (builtins.readFile ./vendor/ztracy/libs/tracy/common/TracyVersion.hpp);
          part =
            name:
            lib.head (
              lib.findFirst (m: m != null) (throw "TracyVersion.hpp has no ${name}") (
                map (builtins.match ".*[^a-zA-Z]${name} = ([0-9]+).*") lines
              )
            );
        in
        "${part "Major"}.${part "Minor"}.${part "Patch"}";
    in
    {
      packages = forAllSystems (pkgs: {
        # nix/package.nix is the file that would go to nixpkgs. Here it builds
        # from this checkout instead of the release tarball.
        tinyradio = (pkgs.callPackage ./nix/package.nix { }).overrideAttrs {
          src = localSrc;
          version = "0.1.1-dev";
        };
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.tinyradio;
      });

      apps = forAllSystems (pkgs: {
        # `nix run .#tracy`: the profiler GUI that matches the vendored client.
        tracy = {
          type = "app";
          program = lib.getExe' pkgs.tracy "tracy";
        };
      });

      checks = forAllSystems (pkgs: {
        # The package build runs `zig build test`.
        tinyradio = self.packages.${pkgs.stdenv.hostPlatform.system}.tinyradio;

        tracy-version = pkgs.runCommand "tracy-client-matches-gui" { } (
          if vendoredTracyVersion == pkgs.tracy.version then
            "touch $out"
          else
            ''
              echo "vendored Tracy client is ${vendoredTracyVersion}, nixpkgs Tracy GUI is ${pkgs.tracy.version}." >&2
              echo "Copy \$(nix build --print-out-paths nixpkgs#tracy.src)/public over vendor/ztracy/libs/tracy." >&2
              exit 1
            ''
        );
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            zig_0_17
            zls_0_17
            nixfmt
            watchexec
            # rtl_test and friends, for checking the dongle outside the app.
            rtl-sdr
            perf
            # Profiler GUI, same release as the vendored client.
            tracy
          ];
          # So `zig build run` can dlopen the radio and audio libraries.
          LD_LIBRARY_PATH = lib.makeLibraryPath [
            pkgs.rtl-sdr
            pkgs.libpulseaudio
          ];
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
