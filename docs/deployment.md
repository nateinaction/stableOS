# Deployment

## Where it runs

- **Published OCI image:** `ghcr.io/nateinaction/stableos` (`:latest` and `:<commit-sha>`), built for `linux/amd64` on GitHub Actions (`ubuntu-24.04`).
- **Target hosts:** bare-metal Fedora Atomic / bootc machines (including MacBook hardware needing `broadcom-wl` and `applesmc`), switched onto `ghcr.io/nateinaction/stableos:latest` or installed from an installer ISO.
- **Installer ISO:** built on demand via GitHub Actions and uploaded as a workflow artifact (`iso`), or built locally with `make iso` into `output/bootiso/stableos.iso`.

## Required credentials

| Name | Where configured | Purpose |
| --- | --- | --- |
| `GITHUB_TOKEN` | Built-in GitHub Actions token | Pushes images to GHCR (`packages: write` on `build`), pulls private/GHCR images (`packages: read` on `iso`), and tags GitHub releases (`contents: write` on `release`). |
| `SIGNING_SECRET` | Repository Actions secret | Cosign private key matching [`cosign.pub`](../cosign.pub), used to sign the pushed manifest digest on `main`. |

## Where state is stored

- **Immutable root (`/`):** replaced atomically on every `bootc upgrade`.
- **Machine-local state (`/var`, `/etc`):** persists across image upgrades. The Nix store lives in `/var/nix` and is bind-mounted onto `/nix` at boot (`nix-store-init.service` and `nix.mount`).
- **User state (`/home`):** persists across image upgrades; dotfiles and personal config are managed outside this repo with `chezmoi`.

## Rollout and rollback

1. Merging a PR to `main` triggers `.github/workflows/ci.yaml`:
   - `lint` runs the gitleaks commit scan and `checks.x86_64-linux.pre-commit`.
   - `check` runs `nix flake check`.
   - `build` builds `Containerfile`, runs `container-structure-test`, pushes `:latest` and `:<sha>` to GHCR, and signs the manifest digest with `cosign`.
   - `release` runs `semantic-release` to create a `vX.Y.Z` GitHub release from conventional commits.
2. Installed hosts enforce signature verification against `/etc/pki/containers/stableos.pub` via `/etc/containers/policy.json`.
3. Hosts pull updates automatically via `bootc-fetch-apply-updates.timer`, or on demand with:

   ```bash
   sudo bootc upgrade          # stage for next reboot
   sudo bootc upgrade --apply  # stage and reboot
   ```

4. If a deployment misbehaves, roll back to the previous deployment:

   ```bash
   sudo bootc rollback
   ```

   You can also choose the prior deployment directly from the bootloader menu.

## Where CI config lives

- [`.github/workflows/ci.yaml`](../.github/workflows/ci.yaml): lint, flake check, image build, structure tests, GHCR publish, cosign signing, and semantic-release.
- [`.github/workflows/pr-title.yaml`](../.github/workflows/pr-title.yaml): enforces conventional PR titles for squash merges.
- [`.github/workflows/iso.yml`](../.github/workflows/iso.yml): on-demand `bootc-image-builder` installer ISO build.
- [`.releaserc.json`](../.releaserc.json): semantic-release configuration (`v${version}` tags on `main`).
