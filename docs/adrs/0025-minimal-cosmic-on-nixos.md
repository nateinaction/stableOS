# Minimal COSMIC desktop on NixOS

- Status: accepted
- Date: 2026-12-29
- Deciders: nateinaction
- Guiding principles: [Prefer Memory-Safe Tooling](../ARCHITECTURE.md#3-prefer-memory-safe-tooling), [Layered Software Delivery](../ARCHITECTURE.md#4-layered-software-delivery), [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things), [User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build)
- Supersedes: [ADR 0006](0006-desktop-environment.md)

## Context and Problem Statement

[ADR 0006](0006-desktop-environment.md) chose COSMIC as stableOS's desktop
environment when the OS was built on Fedora Atomic's `cosmic-atomic:44`
container image and seeded defaults via `/etc/skel`.

With stableOS now built on NixOS with impermanence
([ADR 0020](0020-build-on-nixos-with-impermanence.md)), Nix-native software
delivery ([ADR 0022](0022-nix-native-software-delivery.md)), and standalone
Home Manager ([ADR 0023](0023-declarative-user-state-home-manager.md)), the
desktop layer is composed directly from `services.desktopManager.cosmic` and
`services.displayManager.cosmic-greeter` rather than an upstream container
image.

Out of the box, NixOS's COSMIC module also installs optional standalone COSMIC
applications that duplicate stableOS's established OS/user stack — notably
`cosmic-term` (duplicating Alacritty, [ADR 0017](0017-terminal-emulator-alacritty.md)),
`cosmic-edit` (duplicating Helix, [ADR 0014](0014-default-editor.md)), and
`cosmic-store` (auto-installed when Flatpak is enabled, duplicating declarative
`nix-flatpak`, [ADR 0022](0022-nix-native-software-delivery.md)) — while
COSMIC's default `system_actions` still binds `Super+T` to `cosmic-term` and
`/var/lib/cosmic-greeter` was not explicitly listed in impermanence.

## Considered Options

- **Full default NixOS COSMIC (`services.desktopManager.cosmic.enable = true`):**
  simplest module definition, but ships duplicate terminal, editor, app store,
  and optional media/viewer/wallpaper packages and leaves `Super+T` bound to
  `cosmic-term`.
- **Replace COSMIC with KDE Plasma 6:** mature Wayland/KWin stack, but trades
  away COSMIC's Rust memory-safe desktop foundation under
  [principle 3](../ARCHITECTURE.md#3-prefer-memory-safe-tooling) and increases
  closure size.
- **Minimal NixOS COSMIC + `cosmic-greeter`:** keep COSMIC as the single
  canonical Rust desktop environment, exclude duplicate/optional non-core
  COSMIC apps via `environment.cosmic.excludePackages`, wire Alacritty as the
  system `Terminal` action, and persist `/var/lib/cosmic-greeter`.

## Decision Outcome

Chosen: **minimal COSMIC on NixOS**, enabled via
`services.desktopManager.cosmic.enable = true` and
`services.displayManager.cosmic-greeter.enable = true` in
`modules/desktop.nix`, superseding [ADR 0006](0006-desktop-environment.md)'s
Fedora Atomic `cosmic-atomic` and `/etc/skel` delivery model.

- **Single memory-safe desktop:** retain COSMIC and `cosmic-greeter` to uphold
  [Prefer Memory-Safe Tooling](../ARCHITECTURE.md#3-prefer-memory-safe-tooling)
  and [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things).
- **Minimal non-core package footprint:** exclude duplicate and optional
  non-core packages via `environment.cosmic.excludePackages` (`cosmic-edit`,
  `cosmic-player`, `cosmic-reader`, `cosmic-store`, `cosmic-term`,
  `cosmic-viewer`, `cosmic-wallpapers`) while keeping all COSMIC core
  components (`cosmic-comp`, `cosmic-panel`, `cosmic-files`, `cosmic-settings`,
  `cosmic-screenshot`, `cosmic-theme-bundles`, etc.) intact.
- **System default terminal aligned with ADR 0017:** override only the
  `Terminal` entry in `com.system76.CosmicSettings.Shortcuts/v1/system_actions`
  via `lib.hiPrio` from `cosmic-term` to `alacritty`, inheriting all other
  upstream system actions cleanly on upgrades.
- **Explicit greeter state persistence:** add `/var/lib/cosmic-greeter`
  (`cosmic-greeter:cosmic-greeter`, `0750`) to
  `stableos.impermanence.extraDirectories`.
- **User preferences stay in Home Manager:** personal COSMIC settings (theme
  mode, dock/panel layout, shortcuts, touchpad tuning) live in
  `nateinaction/dotfiles` ([ADR 0023](0023-declarative-user-state-home-manager.md))
  rather than `/etc/skel`.

### Consequences

- Good: retains a memory-safe Rust desktop stack while eliminating duplicate
  terminal, editor, and graphical software-store packages.
- Good: `Super+T` and terminal system actions launch Alacritty out of the box
  without needing to rebuild any COSMIC Rust derivations.
- Good: excluding only non-core packages avoids triggering NixOS's
  `showExcludedPkgsWarning` core-package guard, and `cosmic-theme-bundles`
  continues to supply the default dark/light wallpapers.
- Good: greeter state persistence under `/var/lib/cosmic-greeter` is explicit
  and matches the impermanence allowlist contract.
- Bad: excluding `cosmic-term` means hosts relying on `modules/desktop.nix`
  depend on the `system_actions` override to keep `Super+T` working unless
  users override `system_actions` themselves.

### Revisit Triggers

- If NixOS or upstream COSMIC introduces a first-class option to set the
  default terminal system action without shadowing `system_actions`, drop the
  `lib.hiPrio` patch.
- If a future COSMIC release promotes any excluded package into required core
  desktop functionality (triggering `showExcludedPkgsWarning`), remove it from
  `environment.cosmic.excludePackages`.
