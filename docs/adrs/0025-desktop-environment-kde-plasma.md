# Use the KDE Plasma 6 desktop environment

- Status: accepted
- Date: 2026-12-28
- Deciders: nateinaction
- Guiding principles: [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things), [Layered Software Delivery](../ARCHITECTURE.md#4-layered-software-delivery), [User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build), [Prefer Memory-Safe Tooling](../ARCHITECTURE.md#3-prefer-memory-safe-tooling)
- Supersedes: [ADR 0006](0006-desktop-environment.md)

## Context and Problem Statement

[ADR 0006](0006-desktop-environment.md) chose COSMIC as stableOS's desktop
environment, originally coupled to the Fedora Atomic `cosmic-atomic` base image
and motivated by the
[Prefer Memory-Safe Tooling](../ARCHITECTURE.md#3-prefer-memory-safe-tooling)
principle.

With stableOS now built on NixOS ([ADR 0020](0020-build-on-nixos-with-impermanence.md)),
the desktop environment is no longer tied to an upstream container base image.
In daily use on real hardware (especially the Intel Haswell `MacBookAir6,2`),
COSMIC's younger Wayland/compositor stack has shown practical gaps in hardware
and desktop integration — including HiDPI/display behavior, trackpad gestures,
and workspace/i18n workarounds that had to be patched directly in
`modules/desktop.nix`.

[Principle 3](../ARCHITECTURE.md#3-prefer-memory-safe-tooling) is explicitly a
strong tiebreaker rather than an absolute rule: credible maturity, features, and
integration cost may override it. At the same time,
[One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things) requires
committing to a single canonical desktop environment rather than shipping two
side by side.

## Considered Options

- **Keep COSMIC (`services.desktopManager.cosmic` + `cosmic-greeter`):**
  memory-safe Rust implementation, but requires carrying ongoing workarounds and
  accepting hardware/Wayland integration rough edges while COSMIC matures.
- **GNOME (`services.desktopManager.gnome` + `gdm`):** mature Wayland support
  and polished touchpad gestures, written primarily in C, but opinionated
  customization model and heavier extension reliance for workstation workflows.
- **KDE Plasma 6 (`services.desktopManager.plasma6` + `plasma-login-manager`):**
  mature, Wayland-native KWin compositor with strong HiDPI, fractional scaling,
  trackpad gesture, and hardware/laptop integration; written primarily in C++/Qt.
  NixOS 26.11 ships first-class `plasma6` and native Wayland
  `plasma-login-manager` modules with granular package exclusion so the OS layer
  can stay minimal.

## Decision Outcome

Chosen: **minimal KDE Plasma 6**, enabled via
`services.desktopManager.plasma6.enable = true` and
`services.displayManager.plasma-login-manager.enable = true`, completely
replacing COSMIC and `cosmic-greeter` in `modules/desktop.nix`.

Hardware and Wayland compatibility (HiDPI/scaling, multi-finger trackpad
gestures, power/display management, and MacBook Air day-to-day polish) override
the memory-safety tiebreaker here. To keep the desktop layer aligned with
[Layered Software Delivery](../ARCHITECTURE.md#4-layered-software-delivery),
[One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things), and
[User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build):

- **Single canonical desktop:** COSMIC, `cosmic-greeter`, and the COSMIC
  workspace/i18n workarounds are removed rather than shipped alongside Plasma.
- **Native Wayland login manager:** `plasma-login-manager` is used instead of
  SDDM, with `/var/lib/plasmalogin` persisted via
  `stableos.impermanence.extraDirectories`.
- **Minimal package footprint:** `programs.kde-pim.enable = false` avoids
  pulling in Akonadi/MariaDB and the KDE PIM suite, and
  `environment.plasma6.excludePackages` strips optional standalone KDE
  applications (`konsole`, `kate`, `ktexteditor`, `discover`, `ark`, `elisa`,
  `gwenview`, `okular`, `khelpcenter`, `krdp`, `qrca`, `ffmpegthumbs`,
  `plasma-keyboard`, `qtvirtualkeyboard`, `plasma-workspace-wallpapers`,
  `union`). Core Plasma desktop integration (`dolphin`, `spectacle`, and
  `xdg-utils`/`qdbus`/browser-integration plumbing) remains in the desktop
  layer, while Alacritty ([ADR 0017](0017-terminal-emulator-alacritty.md)),
  Helix ([ADR 0014](0014-default-editor.md)), and Home Manager / `nix-flatpak`
  ([ADR 0022](0022-nix-native-software-delivery.md),
  [ADR 0023](0023-declarative-user-state-home-manager.md)) continue to own
  terminal, editor, and user GUI software.

### Consequences

- Good: mature KWin Wayland compositor with reliable HiDPI scaling, trackpad
  gestures, hardware/power integration, and complete upstream i18n without
  local `.desktop` patching.
- Good: `plasma-login-manager` provides a native Wayland login experience that
  shares KWin and Plasma's configuration model.
- Good: minimal Plasma 6 packaging avoids duplicate terminals, editors,
  software centers, and Akonadi/MariaDB overhead while keeping GUI app choices
  in Home Manager and opt-in Flatpak.
- Bad: trades away COSMIC's Rust memory-safe desktop foundation for a C++/Qt
  stack, accepting an override of
  [principle 3](../ARCHITECTURE.md#3-prefer-memory-safe-tooling) for hardware
  and Wayland maturity.
- Bad: KDE Plasma 6 has a larger closure size than COSMIC even with optional
  applications excluded.

### Revisit Triggers

- If COSMIC reaches parity on Wayland hardware compatibility (HiDPI, trackpad
  gestures, power/display handling, and i18n) without needing local patches,
  re-evaluate returning to a memory-safe desktop under
  [principle 3](../ARCHITECTURE.md#3-prefer-memory-safe-tooling).
- If `plasma-login-manager` hits regressions on target hardware, fall back to
  `services.displayManager.sddm` with Wayland/KWin.
