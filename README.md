# stableOS

A declarative **NixOS** desktop operating system featuring the **COSMIC** desktop environment, **impermanence** (ephemeral `tmpfs` root with an explicit `/persist` allowlist), and **LUKS2 + Btrfs** partitioning via `disko`.

## Overview

stableOS is defined as a Nix flake exporting reusable NixOS modules (`nixosModules.default`), host configurations (`macbook-air`, `desktop`), a custom installer ISO (`nixosConfigurations.iso`), and a QEMU `nixosTest` suite verifying boot, core services, and impermanence across reboots.

## Included System Components

- **COSMIC desktop:** Rust-based Wayland desktop environment and `cosmic-greeter` (ADR 0006).
- **Impermanence + LUKS2/Btrfs (`disko`):** ephemeral `tmpfs` root wiped on every boot, with `@nix`, `@persist`, `@home`, and `@log` Btrfs subvolumes inside LUKS2 (ADR 0020).
- **Core CLI and shell:** `fish` default shell (ADR 0012), `helix` editor (ADR 0014), `alacritty` terminal (ADR 0017), `uutils-coreutils-noprefix` (ADR 0019), and `direnv` + `nix-direnv` (ADR 0023).
- **Networking and credentials:** `tailscale` mesh VPN daemon (ADR 0013) and `1password` CLI + desktop app with polkit integration (ADR 0015 / ADR 0022).
- **Sandboxed GUI tier:** declarative Flatpak via `nix-flatpak` (ships Firefox by default; ADR 0022).
- **Apple MacBookAir6,2 hardware module:** `broadcom_sta` WiFi, `applesmc` keyboard backlight, `mbpfan`, and USB 3.0 SD card reader (`05ac:8406`) quirk + suspend/resume recovery.

## Quick Verification

Enter the dev shell (installs git hooks via `git-hooks.nix`):

```bash
direnv allow   # or: nix develop
```

Run lint and static checks (and the QEMU impermanence VM test on `x86_64-linux`):

```bash
nix flake check
```

Evaluate all host configurations on any platform (including macOS):

```bash
nix eval --raw .#nixosConfigurations.macbook-air.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.iso.config.system.build.isoImage.drvPath
```

## Installation and Updates

See [`docs/deployment.md`](docs/deployment.md) for:

- Building or downloading the custom installer ISO (`stableos-install <host>`)
- Partitioning with `disko` and setting the initial `/persist/passwords/nate` hash
- Staged automatic updates (`system.autoUpgrade` with `operation = "boot"`) and bootloader rollback
- Layering personal user configuration via standalone Home Manager (`nateinaction/dotfiles`)

## Repository Structure

- `flake.nix` / `flake.lock`: NixOS configurations, reusable modules, dev shell, pre-commit checks, and VM tests
- `modules/`: core OS modules (`base`, `desktop`, `disko`, `flatpak`, `impermanence`, `services`, `updates`) and `hardware/macbook-air-6-2.nix`
- `hosts/`: host definitions (`macbook-air`, `desktop`, and the custom installer `iso`)
- `tests/`: QEMU `nixosTest` suite (`stableos-vm.nix`) verifying boot and impermanence persistence across reboots
- `.github/workflows/`: CI (`ci.yaml`), on-demand installer ISO build (`iso.yml`), and conventional PR title check (`pr-title.yaml`)
- `renovate.json`: automated `flake.lock` and GitHub Actions updates
- `docs/`: architecture principles ([`ARCHITECTURE.md`](docs/ARCHITECTURE.md)), ADRs ([`adrs/`](docs/adrs/README.md)), [`deployment.md`](docs/deployment.md), and [`contributing.md`](docs/contributing.md)
- `AGENTS.md`: agent-focused commands, conventions, and traps
- `LICENSE`: MIT license
