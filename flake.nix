{
  description = "stableOS development environment and checks";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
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
            typos.enable = true;
            taplo.enable = true;
            lint-containerfile = {
              enable = true;
              name = "lint Containerfile";
              entry = "${pkgs.hadolint}/bin/hadolint --failure-threshold warning";
              types = [ "dockerfile" ];
            };
            rumdl = {
              enable = true;
              name = "rumdl";
              entry = "${pkgs.rumdl}/bin/rumdl check --no-cache";
              types = [ "markdown" ];
            };
            lint-fish = {
              enable = true;
              name = "check fish config syntax";
              entry = "${pkgs.fish}/bin/fish --no-execute";
              files = "\\.fish$";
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
      checks = forAll (pkgs: {
        pre-commit = hooksFor pkgs { withGit = false; };
      });

      devShells = forAll (
        pkgs:
        let
          hooks = hooksFor pkgs { withGit = true; };
        in
        {
          # Single manifest for the dev/lint/test toolchain shared by local
          # workflows (via direnv + .envrc) and CI (via `nix develop -c ...`).
          # podman is intentionally omitted: it ships in the Fedora Atomic base OS
          # and is preinstalled on CI runners, which run privileged/rootful builds.
          default = pkgs.mkShell {
            packages = hooks.enabledPackages ++ [
              pkgs.cocogitto
              pkgs.container-structure-test
              pkgs.fish
              pkgs.gitleaks
              pkgs.gnumake
              pkgs.hadolint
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
