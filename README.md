# stableOS

A custom Fedora-based operating system built with **bootc** (bootable container), featuring the **COSMIC** desktop environment.

## Overview

stableOS is built on `quay.io/fedora-ostree-desktops/cosmic-atomic:44`, providing a modern COSMIC desktop in an image-mode (immutable root filesystem) setup. The image is built via GitHub Actions and published to `ghcr.io/nateinaction/stableos` for easy distribution and updates.

## Building Locally

### Development environment

The build, lint, and test toolchain (`make`, `hadolint`, `container-structure-test`, `fish`, `rumdl`, `pre-commit`, and git hooks) is defined once in [`flake.nix`](flake.nix), the same manifest CI uses, so local and CI stay in lockstep. You need [Nix](https://nixos.org) (with flakes) and [direnv](https://direnv.net); both ship in stableOS itself.

Enter the dev shell one of two ways:

```bash
direnv allow      # auto-loads the shell on cd (via .envrc), or:
nix develop       # enter it manually
```

`podman` is not part of the flake: it ships in the Fedora Atomic base OS and is preinstalled on CI runners. Override `PODMAN` if yours lives elsewhere.

### Build

Build and test the image with podman:

```bash
make
```

Run the flake lint and static checks:

```bash
nix flake check
```

To create a bootable ISO for installing stableOS on a new machine:

```bash
make output/bootiso/stableos.iso
```

The ISO will be written to `output/bootiso/stableos.iso`.

## Installed Packages

stableOS includes a curated set of applications and tools baked into the image:

- **Tailscale:** Secure networking daemon (run `sudo tailscale up` after first boot to configure).
- **chezmoi:** Dotfile manager for reproducible, versioned user configuration.
- **Alacritty:** Fast, GPU-accelerated terminal emulator (launch from the app grid or run `alacritty`).
- **1Password:** Password manager + browser extension (installed via the official 1Password RPM repo).
- **Nix + direnv:** Multi-user Nix package manager for per-project development environments (see [Nix development environments](#nix-development-environments)).
- **Flathub:** Preconfigured on first boot for easy Flatpak app installation via COSMIC Store.

### Nix development environments

stableOS ships a multi-user [Nix](https://nixos.org) so you can spin up reproducible, per-project toolchains (Go, Rust, etc.) with `nix develop`, with no image rebuild required to add or change an environment.

Because the immutable root can't host a writable `/nix`, the Nix store lives in `/var/nix` and is bind-mounted onto `/nix` at boot. `/var` is machine-local and **persists across image upgrades**, so downloaded toolchains stick around. Flakes and the modern `nix` CLI are enabled by default, and [direnv](https://direnv.net) + [nix-direnv](https://github.com/nix-community/nix-direnv) are wired into fish so a project `.envrc` auto-activates its environment on `cd`.

Keep the manifests in your **dotfiles repo** (or per-project), not in this image. A minimal Rust example:

```nix
# flake.nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [ pkgs.cargo pkgs.rustc pkgs.rust-analyzer ];
      };
    };
}
```

```bash
# .envrc (then run `direnv allow` once)
use flake
```

Enter it manually with `nix develop`, or let direnv load it automatically when you `cd` into the project. Install user-wide tools with `nix profile install nixpkgs#<pkg>` (they land on `PATH` via `~/.nix-profile/bin`).

### Recommended Post-Install Apps

Install these via Flatpak (COSMIC Store or `flatpak install`) after first boot:

- **Firefox:** `flatpak install flathub org.mozilla.firefox` (web browser with great Flatpak integration)

### Post-Install Setup

1. **Install apps via COSMIC Store or Flatpak CLI:** On first boot, Flathub is configured. Use COSMIC Store to browse and install, or install from the terminal:

   ```bash
   flatpak install flathub org.mozilla.firefox
   ```

2. **Tailscale:** After starting Tailscale, authenticate with your account:

   ```bash
   sudo tailscale up
   ```

3. **Dotfiles:** Set up your personal shell config, aliases, and desktop settings with chezmoi:

   ```bash
   chezmoi init --apply nateinaction  # pulls github.com/nateinaction/dotfiles
   ```

   Keep your dotfiles in a **separate repository** from stableOS; the image handles global defaults, while your dotfiles repo handles per-user customization.

### Automatic Updates

stableOS pulls new images weekly and stages them for the next reboot. Check status with:

```bash
systemctl status bootc-fetch-apply-updates.timer
```

To disable automatic updates:

```bash
systemctl disable bootc-fetch-apply-updates.timer
```

## Installation

### On Bare Metal

1. Flash the ISO to a USB drive:

   ```bash
   dd if=output/bootiso/stableos.iso of=/dev/sdX bs=4M status=progress
   ```

   (Replace `/dev/sdX` with your USB device.)

2. Boot the target machine from the USB drive.

3. Run through the Anaconda installer:
   - Create your user account (this user will have `wheel` group privileges).
   - Complete the installation.

4. Reboot into stableOS.

5. Follow the **Post-Install Setup** section above.

### Switching an Existing Fedora Atomic Machine

If you already have a bootc-enabled Fedora Atomic system, switch to stableOS:

```bash
bootc switch ghcr.io/nateinaction/stableos:latest
```

## Updates

After installation, fetch the latest image from GHCR:

```bash
sudo bootc upgrade
```

This pulls new images published to the registry and stages them for the next reboot.

To reboot into the update automatically once it's staged:

```bash
sudo bootc upgrade --apply
```

To check whether an update is available without staging it:

```bash
sudo bootc upgrade --check
```

If an update misbehaves, roll back to the previous deployment:

```bash
sudo bootc rollback
```

## Verifying the Image

Published images are signed with [cosign](https://github.com/sigstore/cosign) using the key in `cosign.pub`. Verify a pulled image against it:

```bash
cosign verify --key cosign.pub ghcr.io/nateinaction/stableos:latest
```

Installed systems also enforce this automatically: `/etc/containers/policy.json` (baked into the image) requires a valid signature for `ghcr.io/nateinaction/stableos`, so `bootc upgrade` refuses any unsigned or mis-signed image.

## Repository Structure

- `Containerfile`: Container image definition
- `flake.nix` / `flake.lock` / `.envrc`: Nix dev shell, git hooks (`git-hooks.nix`), and `checks.pre-commit`
- `Makefile`: Local build, lint, test, and ISO targets
- `.github/workflows/ci.yaml`: Lint, flake check, image build, structure tests, GHCR publish, signing, and release
- `.github/workflows/pr-title.yaml`: Conventional PR title check
- `.github/workflows/iso.yml`: On-demand installer ISO build from a published image
- `.github/CODEOWNERS`: Default repository owners
- `config.toml`: Optional bootc-image-builder configuration
- `container-structure-test.yaml`: Image acceptance tests
- `cosign.pub`: Public key used to verify image signatures
- `_typos.toml`: Spelling exceptions for `typos`
- `renovate.json`: Automated dependency updates
- `.releaserc.json`: Semantic release configuration
- `files/`: Files copied into the image (systemd units, `/etc/skel` defaults, container signature policy, SELinux policy, module configs)
- `docs/`: Architecture principles ([`ARCHITECTURE.md`](docs/ARCHITECTURE.md)), ADRs ([`adrs/`](docs/adrs/README.md)), [`deployment.md`](docs/deployment.md), and [`contributing.md`](docs/contributing.md)
- `AGENTS.md`: Agent-focused commands, conventions, and traps
- `LICENSE`: MIT license

## Notes

- **Flatpak-first approach:** GUI applications like Firefox are installed via Flatpak for better portability and security. System daemons (Tailscale) and apps that ship an official RPM repo (1Password) remain RPM-based.
- **Image mode:** `/` is immutable; system updates are applied to new image layers via `bootc upgrade`. User data in `/home` persists across updates.

## Future Enhancements

- Unattended installation via custom Anaconda kickstart
