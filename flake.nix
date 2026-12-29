{
  description = "stableOS: declarative NixOS desktop OS with KDE Plasma 6 and impermanence";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak";
  };

  outputs =
    inputs@{
      nixpkgs,
      git-hooks,
      ...
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      mkHost =
        {
          system ? "x86_64-linux",
          module,
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs;
          };
          modules = [ module ];
        };

      # One definition: the dev shell installs these as git hooks, and
      # `checks.pre-commit` runs the same set in CI. `withGit` adds the
      # hooks that need a real repository, which the check sandbox lacks.
      hooksFor =
        pkgs:
        { withGit }:
        let
          shared = {
            # The default stages include pre-push, where a fixer would rewrite
            # files mid-push.
            trim-trailing-whitespace = {
              enable = true;
              stages = [ "pre-commit" ];
            };
            end-of-file-fixer.enable = true;
            mixed-line-endings.enable = true;
            check-yaml.enable = true;
            check-json.enable = true;
            check-toml.enable = true;
            check-merge-conflicts.enable = true;
            check-case-conflicts.enable = true;
            check-symlinks.enable = true;
            detect-private-keys.enable = true;
            check-added-large-files = {
              enable = true;
              stages = [ "pre-commit" ];
            };
            destroyed-symlinks = {
              enable = true;
              name = "detect destroyed symlinks";
              entry = "${pkgs.python3Packages.pre-commit-hooks}/bin/destroyed-symlinks";
              types = [ "file" ];
            };
            shellcheck = {
              enable = true;
              excludes = [ "^\\.envrc$" ]; # direnv syntax
            };
            actionlint.enable = true;
            zizmor = {
              enable = true;
              args = [ "--offline" ];
            };
            nixfmt.enable = true;
            statix.enable = true;
            deadnix.enable = true;
            ruff.enable = true;
            ruff-format.enable = true;
            typos.enable = true;
            taplo.enable = true;
            rumdl = {
              enable = true;
              name = "rumdl";
              entry = "${pkgs.rumdl}/bin/rumdl check --no-cache";
              types = [ "markdown" ];
            };
          };
          gitOnly = {
            no-commit-to-branch = {
              enable = true;
              settings.branch = [ "main" ];
            };
            gitleaks.enable = true;
            # The release job reads conventional commit subjects.
            conventional-commit = {
              enable = true;
              name = "conventional commit";
              entry = "${pkgs.cocogitto}/bin/cog verify --ignore-merge-commits --ignore-fixup-commits --file";
              stages = [ "commit-msg" ];
              always_run = true;
            };
          };
        in
        git-hooks.lib.${pkgs.stdenv.hostPlatform.system}.run {
          src = ./.;
          default_stages = [ "pre-commit" ];
          hooks = shared // nixpkgs.lib.optionalAttrs withGit gitOnly;
        };
    in
    {
      nixosModules = {
        default = ./modules/profiles/desktop.nix;
        base = ./modules/profiles/base.nix;
        desktop = ./modules/profiles/desktop.nix;
        server = ./modules/profiles/server.nix;
        macbook-air-6-2 = ./modules/hardware/macbook-air-6-2.nix;
      };

      nixosConfigurations = {
        macbook-air = mkHost {
          module = ./hosts/macbook-air;
        };
        desktop = mkHost {
          module = ./hosts/desktop;
        };
        server = mkHost {
          module = ./hosts/server;
        };
        iso = mkHost {
          module = ./hosts/iso;
        };
      };

      formatter = forAll (
        pkgs:
        pkgs.writeShellApplication {
          name = "stableos-fmt";
          runtimeInputs = [
            pkgs.findutils
            pkgs.nixfmt
            pkgs.ruff
          ];
          text = ''
            find . \
              \( -path ./.git -o -path ./.direnv \) -prune -o \
              -type f -name '*.nix' -print0 | xargs -0 -r nixfmt
            find . \
              \( -path ./.git -o -path ./.direnv \) -prune -o \
              -type f -name '*.py' -print0 | xargs -0 -r ruff format
          '';
        }
      );

      checks = forAll (
        pkgs:
        {
          pre-commit = hooksFor pkgs { withGit = false; };
        }
        // nixpkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
          vm-impermanence = import ./tests/stableos-vm.nix {
            inherit inputs pkgs;
          };
        }
      );

      devShells = forAll (
        pkgs:
        let
          hooks = hooksFor pkgs { withGit = true; };
        in
        {
          # Single manifest for the dev/lint/test toolchain shared by local
          # workflows (via direnv + .envrc) and CI (via `nix develop -c ...`).
          default = pkgs.mkShell {
            packages = hooks.enabledPackages ++ [
              pkgs.cocogitto
              pkgs.gitleaks
              pkgs.nixfmt
              pkgs.ruff
              pkgs.rumdl
            ];
            # CI runs the checks itself; don't write hooks into its checkout.
            shellHook = ''
              if [ -z "''${CI:-}" ]; then
                ${hooks.shellHook}
              fi
            '';
          };
        }
      );
    };
}
