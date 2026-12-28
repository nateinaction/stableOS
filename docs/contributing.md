# Contributing

## Prerequisites

- [Nix](https://nixos.org) with flakes enabled
- [direnv](https://direnv.net) (optional, auto-loads the flake shell on `cd`)
- `podman` (only needed to build the container image, run structure tests, or build an ISO; override `PODMAN` in `make` if it lives outside `PATH`)

## Running locally

Enter the dev shell, which installs git hooks from `flake.nix` (`git-hooks.nix`) and puts all lint/test tools on `PATH`:

```bash
direnv allow   # once, or run `nix develop` manually
```

Build the bootc image or installer ISO:

```bash
make build
make iso
```

## Testing and linting

Run the same check suite CI enforces:

```bash
nix flake check
```

To auto-fix formatting and run every pre-commit hook across all files:

```bash
make fmt
```

To run `container-structure-test` against a locally built image, expose Podman's Docker-compatible socket and run `make test`:

```bash
podman system service --time=0 unix:///tmp/podman.sock &
export DOCKER_HOST=unix:///tmp/podman.sock
make test
```

To validate `renovate.json` after editing it:

```bash
nix shell --inputs-from . nixpkgs#renovate -c renovate-config-validator --strict
```

## Debugging

- **Flake check does not see a new file:** Nix flakes only evaluate git-tracked files. Stage the file with `git add` and re-run `nix flake check`.
- **Containerfile / bootc lint failures:** `Containerfile` ends with `RUN bootc container lint`, so image-mode violations surface during `make build`. Lint syntax before building with `hadolint --failure-threshold warning Containerfile`.
- **SELinux policy debugging:** the Nix daemon socket policy lives in `files/selinux/nix-daemon-socket.te` (see [`docs/adrs/0016-nix-store-on-immutable-host.md`](adrs/0016-nix-store-on-immutable-host.md)). Scratch `audit2allow` files matching `/nix-local.*` are gitignored.
- **Workflow lint failures:** `actionlint` and `zizmor --offline` run inside `nix flake check`; pass PR/step outputs through `env:` instead of interpolating `${{ }}` inside `run:`.

## Commits, PRs, and ADRs

- **Conventional commits:** commit messages and PR titles must follow Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, etc.). The `commit-msg` hook verifies commits locally, and `.github/workflows/pr-title.yaml` checks PR titles (squash merges use the PR title for `semantic-release`).
- **Architectural changes:** adding a system-wide package to `Containerfile` or changing a core OS decision requires an ADR in [`docs/adrs/`](adrs/) following [`docs/adrs/README.md`](adrs/README.md).

## Getting help

Open an issue on [github.com/nateinaction/stableOS/issues](https://github.com/nateinaction/stableOS/issues).
