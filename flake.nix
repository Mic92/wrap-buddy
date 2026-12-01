{
  description = "Patch ELF binaries with stub loader for NixOS compatibility";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      perSystem =
        {
          config,
          pkgs,
          lib,
          ...
        }:
        let
          sources = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              ./include/wrap-buddy
              ./Makefile
              ./src
              ./.clang-tidy
              ./tests
            ];
          };
        in
        {
          packages = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            default = config.packages.wrapBuddy;
            wrapBuddy = pkgs.callPackage ./nix/package.nix { inherit sources; };
            wrapBuddy-unwrapped = config.packages.wrapBuddy.wrapBuddy;
          };

          checks =
            let
              packages = lib.mapAttrs' (n: lib.nameValuePair "package-${n}") config.packages;
              devShells = lib.mapAttrs' (n: lib.nameValuePair "devShell-${n}") config.devShells;
              linuxChecks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
                {
                  clang-tidy = pkgs.callPackage ./nix/clang-tidy.nix {
                    sourceFiles = sources;
                  };
                  test-sanitizers = config.packages.wrapBuddy.passthru.tests.test-sanitizers;
                  test-libcxx = config.packages.wrapBuddy.passthru.tests.test-libcxx;
                  test-no-default-interp-and-libc =
                    config.packages.wrapBuddy.passthru.tests.test-no-default-interp-and-libc;
                }
                // lib.optionalAttrs pkgs.stdenv.hostPlatform.isx86_64 {
                  test-32bit = pkgs.pkgsi686Linux.callPackage ./nix/package.nix { inherit sources; };
                }
              );
            in
            packages // devShells // linuxChecks // { treefmt = config.formatter.check inputs.self; };

          formatter = pkgs.treefmt.withConfig {
            runtimeInputs = [
              pkgs.clang-tools
              pkgs.mdformat
              pkgs.nixfmt-rs
              pkgs.shfmt
            ];
            settings.formatter = {
              clang-format = {
                command = "clang-format";
                options = [ "-i" ];
                includes = [
                  "*.c"
                  "*.cc"
                  "*.h"
                ];
              };
              mdformat = {
                command = "mdformat";
                includes = [ "*.md" ];
              };
              nixfmt = {
                command = "nixfmt";
                includes = [ "*.nix" ];
              };
              shfmt = {
                command = "shfmt";
                options = [
                  "-w"
                  "-i"
                  "2"
                  "-s"
                ];
                includes = [ "*.sh" ];
              };
            };
          };

          devShells.default = pkgs.mkShell {
            inputsFrom = lib.optional pkgs.stdenv.hostPlatform.isLinux config.packages.wrapBuddy;
            packages = [
              pkgs.clang-tools
              pkgs.jq
              pkgs.xxd
              config.formatter
            ];
          };
        };
    };
}
