# Contributing

## Prerequisites

- [Nix](https://nixos.org) with flakes enabled
- [direnv](https://direnv.net) (optional, auto-loads the flake shell on `cd`)

## Running locally

Enter the dev shell, which installs git hooks from `flake.nix` (`git-hooks.nix`) and puts lint and formatting tools on `PATH`:

```bash
direnv allow   # once, or run `nix develop` manually
```

## Testing and linting

Run the flake check suite:

```bash
nix flake check
```

- On macOS (`aarch64-darwin`), this runs `checks.aarch64-darwin.pre-commit` (`nixfmt`, `statix`, `deadnix`, `ruff`, `rumdl`, `typos`, `actionlint`, `zizmor`, etc.).
- On Linux (`x86_64-linux`), this also runs `checks.x86_64-linux.vm-impermanence` (the QEMU `nixosTest` suite verifying boot, core tools, `tailscaled`, `nixos-upgrade.timer`, and ephemeral `/` vs. `/persist` across a reboot).

Validate flake schema and evaluate every NixOS configuration from any platform (including macOS):

```bash
nix flake check --no-build --all-systems
nix eval --raw .#nixosConfigurations.macbook-air.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.server.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.iso.config.system.build.isoImage.drvPath
```

Format `.nix` (`nixfmt`) and `.py` (`ruff format`) files in place:

```bash
nix fmt
```

Validate `renovate.json` after editing it:

```bash
nix shell --inputs-from . nixpkgs#renovate -c renovate-config-validator --strict
```

## Debugging

- **Flake check does not see a new file:** Nix flakes only evaluate git-tracked files. Stage the file with `git add` and re-run `nix flake check`.
- **Conflicting `allowUnfreePredicate` errors:** do not set `nixpkgs.config.allowUnfreePredicate` directly in a module. Append package names to `stableos.nixpkgs.allowedUnfreePackages` or `stableos.nixpkgs.allowedInsecurePackages`.
- **Service loses state on reboot:** `/` is an ephemeral `tmpfs`. Add the service's state directory to `modules/impermanence.nix` or via `stableos.impermanence.extraDirectories` in the owning module or host config.
- **Workflow lint failures:** `actionlint` and `zizmor --offline` run inside `nix flake check`; pass PR/step outputs through `env:` instead of interpolating `${{ }}` inside `run:`.

## Commits, PRs, and ADRs

- **Conventional commits:** commit messages and PR titles must follow Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, etc.). The `commit-msg` hook verifies commits locally, and `.github/workflows/pr-title.yaml` checks PR titles (squash merges use the PR title for `semantic-release`).
- **Architectural changes:** adding a system-wide package or service or changing a core OS decision requires an ADR in [`docs/adrs/`](adrs/) following [`docs/adrs/README.md`](adrs/README.md).

## Getting help

Open an issue on [github.com/nateinaction/stableOS/issues](https://github.com/nateinaction/stableOS/issues).
