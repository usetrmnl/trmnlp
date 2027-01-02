{
  description = "trmnlp: local toolkit for TRMNL plugins";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
      # x86_64-darwin is gone from current nixpkgs unstable.
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      version = self.shortRev or self.dirtyShortRev or "dev";

      # bundix writes the root gem (the Gemfile's `gemspec` line) as a relative
      # path, which is meaningless outside the repository; point it at the
      # flake's own source instead. gemset.nix is regenerated with
      # nix/update-gemset, which also explains its platform handling.
      gemset =
        let imported = import ./gemset.nix;
        in imported // {
          trmnl_preview = imported.trmnl_preview // {
            source = { type = "path"; path = "${self}"; };
          };
        };

      forAllSystems = lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          ruby = pkgs.ruby_4_0;

          # The gems the commands need at run time; the development and test
          # gems stay out, the gemset tags them with their Gemfile groups.
          rubyEnv = pkgs.bundlerEnv {
            name = "trmnlp-gems-${version}";
            gemdir = ./.;
            inherit gemset ruby;
            groups = [ "default" ];
          };

          # `trmnlp test` shells out to these. Firefox is not in nixpkgs for
          # macOS, where the system installation is used, as without Nix.
          runtimePath = lib.makeBinPath (
            [ pkgs.imagemagick pkgs.zbar ]
            ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.firefox ]
          );
        in
        rec {
          trmnlp = pkgs.stdenv.mkDerivation {
            pname = "trmnlp";
            inherit version;

            nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
            dontUnpack = true;

            installPhase = ''
              runHook preInstall

              # bin/trmnlp loads the application with require_relative, so it
              # runs straight from the flake's source; the gems come from
              # rubyEnv through GEM_PATH.
              makeBinaryWrapper ${ruby}/bin/ruby $out/bin/trmnlp \
                --add-flags "${self}/bin/trmnlp" \
                --set GEM_HOME "${rubyEnv}/${ruby.gemPath}" \
                --set GEM_PATH "${rubyEnv}/${ruby.gemPath}" \
                --unset BUNDLE_GEMFILE \
                --prefix PATH : ${runtimePath}

              runHook postInstall
            '';

            meta = {
              description = "Self-hosted web server to develop and preview TRMNL plugins";
              longDescription = ''
                trmnlp is a local web server that eases development and sharing of TRMNL
                plugins. It renders Liquid templates using the TRMNL Design System,
                watches the filesystem for changes, and can push the plugin to trmnl.com.
              '';
              homepage = "https://github.com/usetrmnl/trmnlp";
              changelog = "https://github.com/usetrmnl/trmnlp/blob/main/CHANGELOG.md";
              license = lib.licenses.mit;
              mainProgram = "trmnlp";
              maintainers = with lib.maintainers; [ j0hax ];
              # The systems the flake ships for; meta.platforms entries are
              # strings in current nixpkgs.
              platforms = systems;
            };
          };

          default = trmnlp;
        }
      );

      apps = forAllSystems (
        system:
        let
          trmnlp = {
            type = "app";
            program = "${self.packages.${system}.trmnlp}/bin/trmnlp";
          };
        in
        {
          inherit trmnlp;
          default = trmnlp;
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          ruby = pkgs.ruby_4_0;

          # Every gem in the lock, the development and test groups included, so
          # `bundle exec` never needs to install anything. Bundler runs frozen:
          # it must never rewrite the lockfile with its own BUNDLED WITH, nor
          # resolve the precompiled platform gems the lock also lists.
          devGemEnv = pkgs.bundlerEnv {
            name = "trmnlp-dev-gems-${version}";
            gemdir = ./.;
            inherit gemset ruby;
          };
        in
        rec {
          default = pkgs.mkShell {
            packages =
              [
                ruby
                pkgs.bundix
                pkgs.imagemagick
                pkgs.zbar
                pkgs.nodejs_24
                pkgs.php
                pkgs.python3
              ]
              ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
                pkgs.firefox
                pkgs.libfaketime
              ];

            shellHook = ''
              export GEM_HOME="${devGemEnv}/${ruby.gemPath}"
              export GEM_PATH="$GEM_HOME"
              # The gems in the environment are built from source (the `ruby`
              # platform); bundler must not demand the precompiled platform
              # gems the lock also lists.
              export BUNDLE_FORCE_RUBY_PLATFORM=true
              # Bundler must never rewrite the committed lockfile.
              export BUNDLE_FROZEN=true
              # The path gem (the Gemfile's `gemspec` line) must resolve to the
              # live tree, not to the copy in the store. Entered deeper in the
              # repository, bundler finds the root Gemfile by searching upwards.
              if [ -f Gemfile ]; then
                export BUNDLE_GEMFILE="$PWD/Gemfile"
                export RUBYLIB="$PWD/lib''${RUBYLIB:+:$RUBYLIB}"
              else
                echo "trmnlp: enter this shell from the repository root to put its lib on Ruby's load path" >&2
              fi
            '';
          };
        }
      );

      checks = forAllSystems (system: {
        trmnlp = self.packages.${system}.trmnlp;
      });
    };
}
