# stableOS

A declarative **NixOS** operating system featuring layered base/role/hardware modules (`base`, `desktop` with **COSMIC**, `server`), **impermanence** (ephemeral `tmpfs` root with an explicit `/persist` allowlist), and **LUKS2 + Btrfs** partitioning via `disko`.

## Overview

stableOS is defined as a Nix flake exporting composable NixOS modules (`nixosModules.base`, `nixosModules.desktop` / `default`, `nixosModules.server`, `nixosModules.tang-unlock`, `nixosModules.macbook-air-6-2`), concrete host variants (`macbook-air`, `desktop`, `server`), a custom installer ISO (`nixosConfigurations.iso`), and a QEMU `nixosTest` suite verifying boot, core services, and impermanence across reboots.

## Included System Components

- **Shared headless base (`nixosModules.base`):** ephemeral `tmpfs` root + LUKS2/Btrfs (`disko`), `impermanence`, `zramSwap`, `systemd-boot`, universal `caps:escape` keymap, `fish` default shell (ADR 0012), `helix` editor (ADR 0014), `uutils-coreutils-noprefix` (ADR 0019 / ADR 0022), `direnv` + `nix-direnv` (ADR 0023), `tailscale` (ADR 0013), and staged `system.autoUpgrade` (ADR 0021).
- **Desktop role (`nixosModules.desktop` / `default`):** minimal COSMIC desktop + `cosmic-greeter` (ADR 0025), PipeWire, Bluetooth, `alacritty` terminal (ADR 0017), `1password` CLI + desktop app with polkit integration (ADR 0022), and opt-in declarative Flatpak via `nix-flatpak` (ADR 0022; native Firefox is managed via Home Manager).
- **Server role (`nixosModules.server`):** headless `base` plus hardened key-only SSH defaults.
- **Tang NBDE unlock (`nixosModules.tang-unlock`):** opt-in unattended LUKS unlock in initrd via Clevis and a LAN Tang server with IPv4 wait-online and bounded retry logic (included in `base` with `enable = false`, and also usable standalone by external NixOS hosts).
- **Apple MacBookAir6,2 hardware module (`nixosModules.macbook-air-6-2`):** `broadcom_sta` WiFi, `applesmc` keyboard backlight, `mbpfan`, `thermald`, Intel Haswell VA-API (`intel-vaapi-driver`), and USB 3.0 SD card reader (`05ac:8406`) quirk + suspend/resume recovery.

## Quick Verification

Enter the dev shell (installs git hooks via `git-hooks.nix`):

```bash
direnv allow   # or: nix develop
```

Run lint and static checks (and the QEMU impermanence VM test on `x86_64-linux`):

```bash
nix flake check
```

Validate flake schema and evaluate all host configurations on any platform (including macOS):

```bash
nix flake check --no-build --all-systems
```

## Installation and Updates

See [`docs/deployment.md`](docs/deployment.md) for:

- Composing new host variants or external downstream flakes from `nixosModules.*`
- Building or downloading the custom installer ISO (`stableos-install <host>`)
- Partitioning with `disko` and setting the initial `/persist/passwords/<user>` hash
- Staged automatic updates (`system.autoUpgrade` with `operation = "boot"`) and bootloader rollback
- Layering personal user configuration via standalone Home Manager (`nateinaction/dotfiles`)

## Repository Structure

- `flake.nix` / `flake.lock`: NixOS configurations, reusable modules, dev shell, pre-commit checks, and VM tests
- `modules/`: core OS modules (`base`, `desktop`, `disko`, `flatpak`, `impermanence`, `onepassword`, `tailscale`, `updates`), role profiles (`profiles/base.nix`, `profiles/desktop.nix`, `profiles/server.nix`), and hardware modules (`hardware/macbook-air-6-2*.nix`)
- `hosts/`: host variants (`macbook-air`, `desktop`, `server`, and the custom installer `iso`)
- `tests/`: QEMU `nixosTest` suite (`stableos-vm.nix`) verifying boot and impermanence persistence across reboots
- `.github/workflows/`: CI (`ci.yaml`), weekly NixOS stable release upgrade (`nixos-release.yaml`), on-demand installer ISO build (`iso.yml`), and conventional PR title check (`pr-title.yaml`)
- `renovate.json`: automated `flake.lock` and GitHub Actions updates
- `docs/`: architecture principles ([`ARCHITECTURE.md`](docs/ARCHITECTURE.md)), ADRs ([`adrs/`](docs/adrs/README.md)), [`deployment.md`](docs/deployment.md), and [`contributing.md`](docs/contributing.md)
- `AGENTS.md`: agent-focused commands, conventions, and traps
- `LICENSE`: MIT license
