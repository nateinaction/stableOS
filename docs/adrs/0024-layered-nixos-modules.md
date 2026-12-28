# Layered NixOS modules for multi-variant machines

- Status: accepted
- Date: 2026-12-27
- Deciders: nateinaction
- Guiding principles: [Portability and Reproducibility](../ARCHITECTURE.md#2-portability-and-reproducibility), [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things), [User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build)

## Context and Problem Statement

With `stableOS` moving to NixOS ([ADR 0020](0020-build-on-nixos-with-impermanence.md)),
the repository needs to support multiple machine variants — starting with an
Apple `MacBookAir6,2` laptop, generic x86_64 desktops, headless servers, a
custom installer ISO, and potentially downstream personal or machine-specific
flakes — while keeping user state cleanly separated in a standalone Home Manager
repository ([ADR 0023](0023-declarative-user-state-home-manager.md)).

How should the OS layers (`base`, `desktop`/`server` roles, reusable hardware
modules, and concrete host variants) be organized without either turning the OS
into a monolith or paying excessive multi-repo lockfile churn?

## Considered Options

- **Separate chained flake repositories per layer (`base` repo -> `desktop` repo -> `machine` repo):**
  maximum repo-level isolation, but introduces lockfile-chaining overhead where
  every weekly `nixpkgs` update requires sequential Renovate PRs and CI runs
  across multiple repos and invites input version skew unless every input
  constantly overrides `follows`.
- **Single monolithic OS module with boolean toggles for every host:** keeps one
  `flake.lock`, but couples headless servers to desktop/hardware code and mixes
  machine-specific identity (hostnames, disk IDs, usernames) into shared OS
  modules.
- **Single `stableOS` flake exporting layered composable `nixosModules` + thin `hosts/` variants:**
  maintains one `flake.lock` and one CI pipeline while cleanly separating
  headless `base`, role profiles (`desktop`, `server`), reusable hardware
  modules, and thin per-machine host configs — and exporting every layer so
  external downstream flakes can also consume them directly.

## Decision Outcome

Chosen: **single `stableOS` flake exporting layered composable `nixosModules`
plus thin `hosts/<machine>/` variants**, with user state kept outside this
repository in standalone Home Manager
([ADR 0023](0023-declarative-user-state-home-manager.md)).

1. **Layer 1 — Shared headless base (`nixosModules.base`):** universal OS
   infrastructure suitable for both servers and desktops: Nix settings and
   `/nix/tmp` build scratch space, `systemd-boot`, `zramSwap`, `disko`
   partitioning, core `impermanence` allowlist, `tailscale`, `system.autoUpgrade`,
   `fish` default user shell, `helix`, `uutils-coreutils-noprefix`, `direnv` +
   `nix-direnv`, and universal keyboard remapping (`caps:escape` across Linux
   consoles, early boot, servers, and desktop sessions).
2. **Layer 2 — Role profiles (`nixosModules.desktop`, `nixosModules.server`):**
   - `desktop` (also exported as `nixosModules.default`) layers on `base` to add
     COSMIC + `cosmic-greeter`, PipeWire, Bluetooth, Alacritty, printing,
     `fwupd`, opt-in `nix-flatpak`, and 1Password CLI/GUI.
   - `server` layers on `base` to add headless defaults (hardened key-only SSH,
     no GUI/Flatpak/desktop dependencies).
3. **Layer 3 — Reusable hardware modules & concrete hosts:**
   - Per-model hardware modules (such as `nixosModules.macbook-air-6-2` and its
     shared boot/driver submodule reused by the installer ISO) contain only
     model-specific drivers, firmware, power/thermal tuning, and quirks.
   - Concrete hosts under `hosts/<machine>/` (or an external downstream flake
     importing `stableOS.nixosModules.*`) are thin (~20-line) compositions that
     pick a role profile, import hardware module(s), and supply machine identity
     (`networking.hostName`, `/dev/disk/by-id/...`, username, locale, timezone).
4. **Module-owned impermanence:** each optional service module (`desktop`,
   `flatpak`, `tailscale`, etc.) appends its own persistent directories via
   `stableos.impermanence.extraDirectories`, so headless servers do not carry
   unused desktop bind mounts and enabling a service never silently loses state.
5. **Layer 4 — User state (`nateinaction/dotfiles`):** personal dotfiles,
   desktop session preferences (COSMIC), browser configuration (Firefox), user
   packages, and work profiles live outside `stableOS` in standalone Home
   Manager.

### Consequences

- Good: a single `flake.lock` and CI pipeline validates every module layer and
  every host variant together with zero cross-repo lockfile churn.
- Good: adding a new machine (laptop, desktop, home server, VM) is a small host
  file composing existing layers, and external private/machine flakes can
  consume `stableOS.nixosModules.base` / `.desktop` / `.server` directly.
- Good: headless servers stay minimal without pulling GUI/Wayland/Flatpak
  dependencies while still inheriting impermanence, `tailscale`, `caps:escape`,
  and `system.autoUpgrade`.
- Good: universal ergonomics like `caps:escape` work consistently from early
  boot and server consoles to desktop sessions.
- Bad: personal host entries kept under `hosts/` (such as specific disk IDs or
  usernames) remain visible in the public repository unless moved to a private
  downstream consumer flake.

### Revisit Triggers

- If the number of private or employer-specific hosts outgrows public `hosts/`
  entries, keep only generic reference hosts in `stableOS` and move private
  machine definitions into a thin private consumer flake importing
  `stableOS.nixosModules.*`.
