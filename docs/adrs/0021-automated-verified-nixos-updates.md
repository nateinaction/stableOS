# Automated, verified NixOS updates

- Status: accepted
- Date: 2026-12-27
- Deciders: nateinaction
- Guiding principles: [Verified, Signed Updates](../ARCHITECTURE.md#5-verified-signed-updates), [Continuous, Automated Updates](../ARCHITECTURE.md#6-continuous-automated-updates), [Portability and Reproducibility](../ARCHITECTURE.md#2-portability-and-reproducibility)
- Supersedes: [ADR 0002](0002-automated-updates.md), [ADR 0003](0003-verified-signed-updates.md), [ADR 0004](0004-minimize-update-deltas.md)

## Context and Problem Statement

Under the Fedora Atomic `bootc` architecture, updating and verifying `stableOS`
required three coupled mechanisms:

1. **Renovate + `bootc-fetch-apply-updates.timer`** ([ADR 0002](0002-automated-updates.md)):
   bump the Fedora base digest and pinned artifacts, rebuild the OCI image in
   CI, and stage new images on machines.
2. **Cosign signing + baked container policy** ([ADR 0003](0003-verified-signed-updates.md)):
   sign the published GHCR manifest with a long-lived CI private key so machines
   reject tampered OCI tags.
3. **OCI layer rechunking** ([ADR 0004](0004-minimize-update-deltas.md)):
   post-process images with `hhd-dev/rechunk` and `prev-ref` to keep download
   deltas small.

With `stableOS` moving to a NixOS flake
([ADR 0020](0020-build-on-nixos-with-impermanence.md),
[issue #282](https://github.com/nateinaction/stableOS/issues/282)), this
repository publishes declarative `.nix` source and `flake.lock` rather than a
prebuilt OCI binary image. How should updates be automated, kept bandwidth
efficient, and cryptographically verified?

## Considered Options

- **CI-built Nix binary cache (Cachix or Attic) + custom signing key:** build
  full NixOS closures in GitHub Actions, sign store paths with a project key,
  and push to a hosted binary cache consumed by `system.autoUpgrade`.
- **Renovate + CI-gated `flake.lock` + `system.autoUpgrade` against `cache.nixos.org`:**
  Renovate bumps `flake.lock`, GitHub Actions validates the flake before
  automerge, and hosts pull `github:nateinaction/stableOS#<host>` via
  `system.autoUpgrade` (`operation = "boot"`), verifying binaries against
  NixOS's official signed binary cache and pinned SHA-256 hashes.
- **Manual `nix flake update` and `nixos-rebuild` per machine:** no automation,
  risking stale security updates and per-machine drift.

## Decision Outcome

Chosen: **Renovate + CI-gated `flake.lock` + NixOS `system.autoUpgrade` using
`cache.nixos.org` verification.**

- **Automated dependency updates:** Renovate continues to manage `flake.lock`
  and GitHub Actions pins, with `automerge: true` for passing non-major updates
  and manual review for major changes. Container, `Dockerfile`, and Fedora
  version-cap rules from [ADR 0002](0002-automated-updates.md) are removed.
- **CI as the gate:** GitHub Actions runs `nix flake check` (lint, formatting,
  NixOS configuration evaluation, and `nixosTest` VM checks) on every PR before
  automerge lands on `main`.
- **Unattended staged upgrades on hosts:** Each machine enables
  `system.autoUpgrade` tracking `github:nateinaction/stableOS#<host>` with
  `flags = [ "--refresh" ]`, `dates = "daily"`, `operation = "boot"`, and
  `allowReboot = false`. Hosts do not run `nix flake update` independently, so
  every machine only boots commits that passed CI. Staging for the next boot
  matches `bootc`'s non-disruptive upgrade model, and bootloader generations
  provide instant rollback.
- **Cryptographic verification without cosign:** Because this repository no
  longer publishes opaque OCI binaries, `cosign.pub`, `SIGNING_SECRET`, and
  `/etc/containers/policy.json` are removed. Binary trust comes from:
  - NixOS's official binary cache (`cache.nixos.org`), whose ed25519 signatures
    Nix verifies automatically on every store path.
  - Content SHA-256 hashes pinned in `flake.lock` and custom derivations for
    external/unfree downloads.
  - Human-readable `.nix` config fetched from GitHub over HTTPS/SSH.
- **Native package-level deltas:** Nix store paths are hash-addressed and
  deduplicated natively, so hosts only download store paths that actually
  changed. `hhd-dev/rechunk` and its `prev-ref` coupling are eliminated.

During the NixOS implementation ([issue #282](https://github.com/nateinaction/stableOS/issues/282)),
`docs/ARCHITECTURE.md` (Overview and Principle 5 wording about a project
signing key) will be updated to match this verification model.

### Consequences

- Good: removes GHCR image publishing, `hhd-dev/rechunk`, `cosign.pub`, and
  long-lived `SIGNING_SECRET` key-rotation risk.
- Good: machines receive daily staged security updates automatically without
  interrupting active sessions, and only boot CI-verified `main` commits.
- Good: package-level delta downloads work natively via `/nix/store` with zero
  CI post-processing.
- Good: `cache.nixos.org` covers nearly all packages; unfree/custom derivations
  (`broadcom_sta`, `1password`) build or fetch quickly on host.
- Bad: hosts spend local CPU/RAM evaluating the flake and building any uncached
  kernel module (such as `broadcom_sta` on kernel bumps), rather than pulling a
  single prebuilt artifact.
- Bad: git-level commit signature verification is not enforced by default during
  `system.autoUpgrade` (trust relies on GitHub branch protection, HTTPS
  transport, and `cache.nixos.org` binary signatures).

### Revisit Triggers

- If local build times for custom or unfree packages become noticeable on
  laptops, add a project-signed binary cache (Cachix or Attic) populated by CI.
- If stronger provenance on the flake source itself is desired, add commit
  signature verification in a pre-upgrade check or switch to signed release
  tags.
