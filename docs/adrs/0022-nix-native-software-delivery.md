# Nix-native software delivery

- Status: accepted
- Date: 2026-12-27
- Deciders: nateinaction
- Guiding principles: [Layered Software Delivery](../ARCHITECTURE.md#4-layered-software-delivery), [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things), [User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build)
- Supersedes: [ADR 0007](0007-layered-software-delivery.md), [ADR 0015](0015-password-management.md)

## Context and Problem Statement

[ADR 0007](0007-layered-software-delivery.md) split software delivery across
four separate mechanisms on Fedora Atomic: RPMs baked into `Containerfile`,
Flatpaks installed via a shell script, Nix dev shells/profiles, and chezmoi
dotfiles.

As the setup matured, this created unnecessary overlap and maintenance cost:

- Tools such as `fish`, `helix`, `alacritty`, `direnv`, `nix-direnv`, and
  `tailscale` were declared in both `Containerfile` (as Fedora RPMs) and
  `nateinaction/dotfiles` (as Nix packages for macOS parity), violating
  [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things).
- GUI apps such as Obsidian and Anki overlapped between `flatpaks.txt` and the
  Nix user profile.
- Exceptions like 1Password ([ADR 0015](0015-password-management.md)) required
  third-party RPM repo stanzas inside `Containerfile`.

With `stableOS` moving to NixOS
([ADR 0020](0020-build-on-nixos-with-impermanence.md),
[issue #282](https://github.com/nateinaction/stableOS/issues/282)), system
services, desktop software, and user/dev tooling can all draw from `nixpkgs`
while still preserving sandboxing where it genuinely matters.

## Considered Options

- **Everything in NixOS/Home Manager (drop Flatpak completely):** maximizes
  uniformity (one package source), but gives up Flatpak's portal-based
  application sandboxing for high-exposure GUI apps like web browsers.
- **Nix-first three-tier delivery (NixOS system modules + opt-in Flatpak via
  `nix-flatpak` + Home Manager / per-project Nix flakes):** unifies OS, user,
  and dev software on Nix while retaining declarative Flatpak sandboxing only
  for high-exposure GUI apps.

## Decision Outcome

Chosen: **Nix-first three-tier delivery**, consolidating onto Nix across system
and user layers while keeping Flatpak declaratively for sandboxed GUI apps.

1. **NixOS system modules (this flake):** system daemons, hardware drivers and
   quirks, desktop environment, and privileged integrations (`cosmic`,
   `tailscale`, `broadcom_sta`, `applesmc`, MacBook SD reader recovery,
   `programs._1password` / `programs._1password-gui` (opt-out per host; supersedes
   [ADR 0015](0015-password-management.md)'s Flatpak-only rule),
   `uutils-coreutils-noprefix` via `environment.systemPackages` (pragmatic
   PATH-level implementation of [ADR 0019](0019-rust-uutils-coreutils.md) that
   preserves `cache.nixos.org` hits instead of triggering full-closure rebuilds),
   plus baseline shell/editor availability such as `fish`, `helix`, `alacritty`,
   `direnv`).
2. **Flatpak via `nix-flatpak` (opt-in sandboxed GUI tier):** available for
   GUI applications that specifically benefit from desktop portal isolation
   (such as Discord or other third-party sandboxed apps). Declared in Nix rather
   than an imperative `flatpaks.txt` script, with `/var/lib/flatpak` allowlisted
   in impermanence and an empty system-wide package default so hosts/users opt
   in explicitly.
3. **User and per-project Nix (Home Manager + `flake.nix` / `direnv`):**
   cross-platform user CLI/GUI tooling — including native Firefox via
   `programs.firefox` (giving declarative extensions, preferences, search
   engines, and working native 1Password browser integration across Linux and
   macOS) — and per-project development toolchains
   ([ADR 0023](0023-declarative-user-state-home-manager.md)).

### Decision rule (summary)

- Is it a system daemon, kernel driver, desktop component, or privileged OS
  integration (including 1Password polkit/browser integration)? Put it in a
  **NixOS module** in this flake.
- Is it a GUI app that specifically benefits from Flatpak sandboxing without
  needing native host IPC? Declare it via **`nix-flatpak`**.
- Is it a user-scoped CLI/GUI tool, browser (`programs.firefox` with native
  1Password integration), or cross-platform preference? Put it in
  **Home Manager** (`nateinaction/dotfiles`).
- Is it a project-specific development toolchain? Put it in the project's
  **`flake.nix`**, auto-activated by **direnv**.

### Consequences

- Good: eliminates RPM-vs-Nix package duplication and third-party RPM repo
  definitions; one `nixpkgs` ecosystem serves OS, user, and dev layers.
- Good: preserves opt-in Flatpak sandboxing through Nix instead of a custom
  shell parser while avoiding Flatpak-vs-native IPC friction for Firefox +
  1Password.
- Good: 1Password integrates cleanly on NixOS (`programs._1password` and
  `programs._1password-gui`) and talks natively to Home Manager's Firefox
  extension without the Fedora Flatpak clipboard bug or manual RPM repo setup
  from [ADR 0015](0015-password-management.md).
- Bad: Flatpak still exists as a second runtime alongside Nix for sandboxed GUI
  apps, requiring `/var/lib/flatpak` persistence under impermanence.
- Bad: requires discipline to avoid duplicating user apps between `nix-flatpak`
  and Home Manager on Linux.
