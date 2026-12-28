# Declarative user state with standalone Home Manager and direnv

- Status: accepted
- Date: 2026-12-27
- Deciders: nateinaction
- Guiding principles: [User State Is Declared by Users, Not the Build](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build), [Portability and Reproducibility](../ARCHITECTURE.md#2-portability-and-reproducibility), [One Way to Do Things](../ARCHITECTURE.md#7-one-way-to-do-things)
- Supersedes: [ADR 0008](0008-declarative-user-state.md)

## Context and Problem Statement

[ADR 0008](0008-declarative-user-state.md) split user state across two tools:
chezmoi for `$HOME` configuration files and templating, and Nix (`nix profile`
plus per-project flakes activated by `direnv`) for software.

In daily use across Linux (`stableOS`), personal macOS, and a work MacBook, the
chezmoi + `nix profile` boundary drifted into re-implementing Home Manager by
hand:

- `run_onchange_install-user-packages.sh.tmpl` manually manages a `pkgs.buildEnv`
  profile, symlinks Nerd Fonts into `~/Library/Fonts` and `~/.local/share/fonts`
  (plus `fc-cache`), symlinks `~/.nix-profile/Applications/*.app` into
  `~/Applications` for macOS Spotlight, runs store GC, and tracks content hashes
  in template comments.
- `nix.env.fish.tmpl` and `nix-first-bin` hand-wire Nix PATH ordering on macOS,
  and a custom Python test harness exists solely to validate the 3-profile
  matrix (`linux`, `darwin`, `darwin-work`).
- Secret templating in chezmoi (`onepasswordRead`) is not actually used:
  `secrets.env.fish` fetches secrets on demand at runtime via `op read`
  (`with-secret`), so plaintext secrets never need to be rendered into files.

At the same time, three real constraints remain non-negotiable for user state:

1. **Cross-platform compatibility:** identical workflow across Linux (`stableOS`)
   and macOS (including an MDM-managed work MacBook where Homebrew coexists
   with Nix and full system ownership via `nix-darwin` should not be required).
2. **Public dotfiles repository with a private work profile:** the main dotfiles
   repository (`nateinaction/dotfiles`) must stay public so workflows and setups
   can be shared openly, without leaking employer-specific values (GCP project
   IDs, `GOPRIVATE`, Atlassian URLs, internal Claude marketplaces/plugins).
3. **Self-mutating application configs:** some tools (such as Claude Code's
   `~/.claude/settings.json` and COSMIC `.ron` configs) write to their own
   config files and break if given read-only `/nix/store` symlinks.

## Considered Options

- **Keep chezmoi + `nix profile` scripts** (status quo): convenient interactive
  `promptStringOnce` for work values in a public repo and writable files by
  default, but perpetuates two templating/package layers and custom bash glue
  for fonts, macOS apps, PATH, and profile testing.
- **NixOS-integrated Home Manager + `nix-darwin`:** couples user config to
  system rebuilds on Linux and requires `nix-darwin` to manage `/etc` on macOS,
  which creates friction on an MDM-managed work MacBook.
- **Standalone Home Manager + `direnv`, with a private work wrapper flake:**
  one Nix-native user layer across Linux, personal macOS, and work macOS,
  keeping `nateinaction/dotfiles` public and isolating employer values in a
  small private wrapper flake (`dotfiles-work`).

## Decision Outcome

Chosen: **standalone Home Manager** for user packages and dotfiles across Linux
and macOS, paired with **`direnv` (`nix-direnv`)** for per-project development
shells (migration tracked in
[issue #282](https://github.com/nateinaction/stableOS/issues/282)).

- **Standalone across all hosts:** Every machine (NixOS, personal macOS, work
  macOS) activates user state with the same `home-manager switch --flake ...`
  workflow. Keeping Home Manager standalone avoids requiring `nix-darwin` on a
  corporate MacBook while keeping `stableOS` generic and decoupled from user
  preferences ([principle 8](../ARCHITECTURE.md#8-user-state-is-declared-by-users-not-the-build)).
- **Public repo + private work wrapper flake:** `nateinaction/dotfiles` stays
  public and exposes a typed `work` Home Manager module with safe example
  defaults so readers can see the complete architecture. A small private
  repository (`dotfiles-work`) imports `nateinaction/dotfiles` as a flake input
  and supplies the real employer values (`gcpProject`, `goprivate`,
  `atlassianSite`, `jiraProject`, Claude marketplace/plugins, and work-only
  packages).
- **Plain config files first:** Static tool configs (`helix/config.toml`,
  `starship.toml`, `zellij/config.kdl`, `fish/conf.d/*`) remain plain files
  referenced via `xdg.configFile.<path>.source` rather than rewriting every app
  into Nix DSL, keeping configs readable and insulated from Home Manager option
  churn.
- **Mutable configs and runtime secrets:** Self-mutating config files (such as
  `~/.claude/settings.json`) are deployed as writable files via activation copy
  hooks or out-of-store links rather than read-only `/nix/store` symlinks.
  Secrets remain runtime-fetched via `with-secret` (`op read`), keeping
  plaintext credentials out of `/nix/store`.
- **Package source and trust order:** Prefer `nixpkgs` (or SHA-256-pinned
  official upstream `fetchurl` derivations) first on both Linux and macOS; use
  verified Flathub apps only where Linux sandboxing is wanted; fall back to
  official macOS vendor installers or Homebrew Casks (avoiding `:no_check`
  where possible) only when `/nix/store` breaks Apple code signing, Touch ID,
  TCC permissions, or Network Extensions (such as 1Password or Tailscale on
  macOS).
- **Per-project dev shells unchanged:** `direnv` + `nix-direnv` continues to
  auto-activate project `flake.nix` dev shells on `cd`.

### Consequences

- Good: consolidates user packages, dotfiles, font registration, macOS
  `~/Applications` linking (e.g., via `mac-app-util`), and multi-profile matrix
  validation onto a single Nix mechanism, deleting the bash glue and custom
  template harness.
- Good: keeps `nateinaction/dotfiles` public and clean to share while keeping
  employer metadata strictly private in `dotfiles-work`.
- Good: identical user workflow across NixOS, personal macOS, and MDM-managed
  work macOS without requiring `nix-darwin`.
- Good: secrets stay completely outside `/nix/store` via runtime `op read`.
- Bad: adds a small second private repo (`dotfiles-work`) for work machines,
  versus chezmoi's single-repo `promptStringOnce` flow.
- Bad: Home Manager symlinks files read-only by default, requiring explicit
  mutable-file handling for apps that rewrite their own settings.
- Bad: editing a managed dotfile now requires `home-manager switch` instead of
  a sub-second `chezmoi apply`.

### Revisit Triggers

- If `home-manager switch` friction or mutable-config workarounds outweigh the
  benefits of unified Nix user-state management, reconsider splitting mutable
  dotfiles back into chezmoi while keeping Home Manager or Nix profiles strictly
  for packages.
