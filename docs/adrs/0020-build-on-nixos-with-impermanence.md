# Build on NixOS with impermanence

- Status: accepted
- Date: 2026-12-27
- Deciders: nateinaction
- Guiding principles: [Immutability and Reliability](../ARCHITECTURE.md#1-immutability-and-reliability), [Portability and Reproducibility](../ARCHITECTURE.md#2-portability-and-reproducibility), [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things)
- Supersedes: [ADR 0001](0001-immutable-operating-system.md), [ADR 0005](0005-single-build-toolchain.md), [ADR 0016](0016-nix-store-on-immutable-host.md)

## Context and Problem Statement

[ADR 0001](0001-immutable-operating-system.md) chose a Fedora Atomic `bootc`
OCI image over NixOS primarily to avoid authoring the entire OS in Nix and to
consume upstream `fedora-ostree-desktops/cosmic-atomic` directly. In practice,
that assumption no longer holds:

- User tooling, custom derivations, and repo CI checks are already authored in
  Nix flakes across `stableOS` and `nateinaction/dotfiles`, so the Nix learning
  curve is already behind us.
- Hosting Nix on an immutable Fedora Atomic root imposed substantial ongoing
  complexity ([ADR 0016](0016-nix-store-on-immutable-host.md)): `/opt` and
  `/usr/local` symlink workarounds, a `/var/nix` bind mount, a first-boot
  seeding oneshot to avoid tmpfiles races, and a custom compiled SELinux policy
  module that cannot be validated in container builds and broke on second boot.
- Core tools (`fish`, `helix`, `alacritty`, `direnv`, `nix-direnv`, `tailscale`)
  ended up duplicated between `Containerfile` RPMs and the cross-platform Nix
  user flake, conflicting with [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things).
- Hardware support (Broadcom `wl` via RPMFusion `akmods` root-dropping hacks)
  and OCI delta optimization (`hhd-dev/rechunk`) required bespoke workarounds
  that NixOS handles natively.

Because `stableOS` is a personal daily-driver OS and a clean reinstall (hard
cut, no in-place migration) is acceptable, the question is whether to stay on
Fedora Atomic `bootc` or rebuild `stableOS` directly on NixOS while preserving
strict OS immutability.

## Considered Options

- **Stay on Fedora Atomic `bootc` + Nix on `/var/nix`** (status quo): keeps
  enforcing SELinux out of the box and prebuilt OCI images, but preserves the
  ADR 0016 bind-mount/SELinux maintenance tax, RPM-vs-Nix duplication, and
  slower container-rebuild iteration.
- **Standard NixOS (mutable `/` with read-only `/nix/store`)**: eliminates all
  Fedora-hosting-Nix workarounds and provides hash-pinned reproducibility and
  atomic generations, but leaves `/` writable so unmanaged files in `/etc` or
  `/var` can accumulate drift across reboots.
- **NixOS with impermanence (ephemeral `/` + explicit `/persist` allowlist)**:
  combines NixOS's native read-only `/nix/store` and atomic generations with a
  root filesystem wiped on every boot (`tmpfs` or root snapshot rollback),
  bind-mounting only declared persistent paths from `/persist`.

## Decision Outcome

Chosen: **NixOS with impermanence**, defined as a declarative Nix flake in this
repository (implementation tracked in
[issue #282](https://github.com/nateinaction/stableOS/issues/282)).

- **Native NixOS base:** Replaces `Containerfile`, `bootc`, RPMFusion `akmods`,
  and the entire [ADR 0016](0016-nix-store-on-immutable-host.md) `/var/nix`
  bind-mount and SELinux module stack. COSMIC remains the desktop environment
  ([ADR 0006](0006-desktop-environment.md)), now enabled through NixOS's native
  `services.desktopManager.cosmic` and `services.displayManager.cosmic-greeter`
  modules.
- **Impermanence for strict root immutability:** `/` is ephemeral and reset on
  every boot. Only explicitly allowlisted machine-local state (such as
  `/var/lib/nixos`, `/var/lib/tailscale`, `/var/lib/bluetooth`,
  `/etc/NetworkManager/system-connections`, `/etc/ssh`, `/etc/machine-id`, and
  `/var/lib/flatpak`) plus `/home` persists under `/persist` via the
  `impermanence` module. Anything written outside declared paths vanishes on
  reboot, providing stronger anti-drift guarantees than Fedora Atomic's mutable
  `/var`.
- **Layered, composable NixOS modules:** The flake separates a generic headless
  `base` module (suitable for both servers and desktops), role modules
  (`desktop`, `server`) layered on top, and reusable per-model hardware modules
  so individual machines are thin host variants (either under `hosts/` or in a
  downstream flake importing `stableOS.nixosModules.*`).
- **Declarative disks and installer ISO:** Partition layout is declared with
  `disko`, and the flake exports a custom installer ISO replacing
  `bootc-image-builder`.
- **Hard cut:** No in-place migration from Fedora Atomic is supported; existing
  machines reinstall from the NixOS flake.

### Consequences

- Good: eliminates the entire ADR 0016 Nix-on-immutable-root workaround stack
  (bind mount, seed oneshot, custom SELinux module) and RPMFusion `akmods`
  scripting.
- Good: end-to-end hash-pinned reproducibility across kernel, drivers, desktop,
  and system tools, with atomic bootloader generations and instant rollback.
- Good: impermanence enforces strict root immutability across reboots so
  unlisted files in `/` or `/etc` cannot silently accumulate drift.
- Good: faster local iteration (`nixos-rebuild test` / `boot`) and stronger CI
  validation via `nixosTest` QEMU VM tests that can verify services and reboots.
- Bad: gives up Fedora's out-of-the-box enforcing SELinux policy (NixOS offers
  AppArmor, which is less turnkey than Fedora's targeted desktop policy).
- Bad: impermanence adds explicit allowlist maintenance whenever a new stateful
  service needs persistent storage under `/var/lib` or `/etc`.
- Bad: requires a clean reinstall on existing machines.

### Revisit Triggers

- If a mandatory desktop or hardware workload proves incompatible with NixOS
  packaging or COSMIC on NixOS regresses severely relative to upstream.
- If impermanence allowlist upkeep becomes disproportionate to its anti-drift
  value, evaluate relaxing to standard NixOS while keeping read-only
  `/nix/store`.
