# Architecture & Guiding Principles

## Overview

stableOS is a personal daily-driver operating system built as a declarative **NixOS** flake with **impermanence**, featuring the COSMIC desktop. This document captures the guiding principles that shape architecture and design decisions. These principles are mutable and can evolve; for immutable records of *specific decisions and their rationale*, see [`docs/adrs/`](adrs/).

## Guiding Principles

These are principle-level statements. They describe *what* stableOS values and *why*, not the specific mechanisms that implement them (those belong in ADRs; see [`docs/adrs/`](adrs/)).

Every guiding principle should have at least one related ADR that records a concrete decision applying it. A principle with no supporting ADR is aspirational rather than established, and should be treated as a candidate for either grounding in a real decision or removal.

### 1. Immutability and Reliability

The system store is read-only, the root filesystem is ephemeral across reboots, and all OS state is defined declaratively. This ensures:

- **No configuration drift:** the running system matches the committed flake definition, and unlisted writes to `/` or `/etc` vanish on reboot while allowlisted `/persist` state survives.
- **Atomic upgrades:** an upgrade builds a complete new generation for the next boot; a bad upgrade never leaves the machine unbootable.
- **One-command rollback:** picking the prior bootloader generation recovers from a bad upgrade immediately.
- **Auditability:** system configuration lives in version control, not accumulated in machine-local state.

### 2. Portability and Reproducibility

The declaration is the configuration. Installing stableOS on new hardware reproduces the same known-good state automatically:

- All system-level customization is declared in NixOS modules and pinned in `flake.lock`.
- Disk partitioning (`disko`) and persistent directories (`impermanence`) are declared alongside the OS configuration.
- Per-user state is layered on top declaratively via standalone Home Manager so every machine starts from the same known-good OS base.

### 3. Prefer Memory-Safe Tooling

When choosing software for the OS, prefer tools and libraries built on memory-safe languages (Rust, Go, etc.) over memory-unsafe equivalents (C, C++), all else being roughly equal. This is a strong tiebreaker, not an absolute rule; credible maturity, features, and integration cost may override it.

**Rationale:** A systemic reduction in an entire class of bugs (buffer overflows, use-after-free, data races) that compromise safety and reliability.

### 4. Layered Software Delivery

Software is delivered in tiers, each with appropriate constraints and distribution mechanisms:

1. **System modules (NixOS):** daemons, kernel drivers, desktop environment, and privileged integrations.
2. **Sandboxed GUI software (opt-in Flatpak via `nix-flatpak`):** high-exposure GUI programs such as web browsers that benefit from desktop portal isolation.
3. **User and developer environments (standalone Home Manager + per-project Nix flakes):** cross-platform user tools and per-project toolchains kept separate from the OS definition.

Adding a system-wide package or service to the OS modules must be accompanied by an ADR recording the decision and its rationale.

### 5. Verified, Signed Updates

All installed binaries and fetched artifacts must be cryptographically verified before entering the system:

- Nix verifies ed25519 binary cache signatures from `cache.nixos.org` automatically on every store path.
- External or unfree downloads are verified against SHA-256 hashes pinned in `flake.lock` and Nix derivations.
- Hosts only pull CI-verified commits from `main`.

### 6. Continuous, Automated Updates

The OS should pull new versions automatically and stage them for the next reboot, keeping the system current with minimal user friction:

- Renovate updates `flake.lock` on a schedule and automerges changes that pass CI.
- A scheduled `system.autoUpgrade` timer builds and stages the new generation for the next reboot (`operation = "boot"`, `allowReboot = false`).
- Bootloader generations provide an immediate escape hatch if an update misbehaves.

### 7. One Way to Do Things

Provide a single, canonical way to accomplish any given task. Do not ship two things that perform the same function: pick one and commit to it. A single well-supported path is easier to document, secure, and maintain. Redundant options create decision fatigue, drift, and duplicated maintenance for no real benefit.

### 8. User State Is Declared by Users, Not the Build

The OS flake defines the system, not the person using it. Personal dotfiles, user-scoped applications, and work-specific configuration live outside `stableOS` so users can reproduce their environment across Linux and macOS:

- The OS flake stays focused on hardware, services, and shared defaults.
- User state is expressed declaratively (standalone Home Manager in a separate dotfiles repo) so it can be version-controlled, audited, and reapplied on any machine.
- Separating user state from the OS flake keeps system upgrades clean and avoids coupling personal preferences to OS modules.

### 9. Prefer Responsive, Low-Overhead Tooling

When choosing software for the OS, prefer the option that is faster and lighter, all else being roughly equal. This is a strong tiebreaker, not an absolute rule; correctness, safety, and features may still override it.

**Rationale:** Overhead compounds across a system that is always running, so a lighter default keeps the whole machine snappier and leaves more headroom for everything else sharing it.

## Decision-Making Workflow

1. **Small decisions, tactical questions:** Settled inline in code. Update this file if a new principle emerges.
2. **Significant architectural decisions:** Propose an ADR (see [`docs/adrs/`](adrs/)) so the rationale is recorded and future contributors understand the context.
3. **Principle changes or clarifications:** Update this file and propose via PR for discussion.

See [`docs/adrs/README.md`](adrs/README.md) for the ADR process and existing decisions.
