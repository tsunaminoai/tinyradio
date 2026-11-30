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

      # Only what the build reads. Keeps zig-pkg/, .zig-cache/, zig-out/,
      # .devbox/ and the test recordings out of the store.
      localSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./build.zig
          ./build.zig.zon
          ./src
          ./vendor
        ];
      };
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

      checks = forAllSystems (pkgs: {
        # The package build runs `zig build test`.
        tinyradio = self.packages.${pkgs.stdenv.hostPlatform.system}.tinyradio;
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            zig_0_17
            zls_0_17
            nixfmt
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
