# Deployment

## Module layers and machine variants

stableOS is structured in layers so individual machines are thin variants (either under `hosts/` here or in a separate downstream flake importing `stableOS.nixosModules.*`):

1. **`nixosModules.base`:** shared headless OS base (`nix`, `systemd-boot`, `zramSwap`, `/nix/tmp` for `nix-daemon`, `caps:escape` console/XKB keymap, `disko`, `impermanence`, `tailscale`, opt-in `tangUnlock`, `system.autoUpgrade`, `fish`, `helix`, `uutils-coreutils-noprefix`, `direnv`). Suitable for both servers and desktops, and self-contained for downstream flakes without needing `specialArgs.inputs`.
2. **`nixosModules.desktop` / `nixosModules.server`:** role profiles layered on `base`. `desktop` (also exported as `nixosModules.default`) adds COSMIC, PipeWire, Bluetooth, Alacritty, printing, `fwupd`, `nix-flatpak`, and 1Password. `server` adds hardened SSH defaults without GUI packages.
3. **Optional standalone modules (`nixosModules.tang-unlock`, `nixosModules.macbook-air-6-2`, etc.):** reusable opt-in features (such as unattended LUKS unlock via Clevis and a LAN Tang server) and per-model drivers and quirks.
4. **Hosts (`hosts/<name>/`):** concrete machine variants combining a role profile, hardware module(s), and host-specific values (`hostName`, `stableos.disk.device` by `/dev/disk/by-id/...`, `stableos.user.name`, `stableos.locale`, `stableos.timeZone`).
5. **User state (`nateinaction/dotfiles`):** standalone Home Manager layered outside this repository (ADR 0023).

## Target hosts

- `macbook-air`: Apple MacBookAir6,2 (`x86_64-linux`), `desktop` profile + `macbook-air-6-2` hardware module (`broadcom_sta`, `applesmc`, `mbpfan`, `thermald`, `intel-vaapi-driver`, SD card reader suspend/resume recovery), pinned `/dev/disk/by-id/ata-APPLE_SSD_SD0128F_132976402814`, LUKS2 + Btrfs.
- `desktop`: generic `x86_64-linux` workstation (`desktop` profile), `/dev/nvme0n1`, LUKS2 + Btrfs.
- `server`: generic `x86_64-linux` headless server (`server` profile), `/dev/nvme0n1`, LUKS2 + Btrfs.
- `iso`: custom minimal NixOS installer ISO (`x86_64-linux`) with `disko`, shared MacBookAir6,2 boot/WiFi drivers, NetworkManager, and `stableos-install`.

## Where state is stored

- **Ephemeral root (`/`):** mounted on `tmpfs` (`2G`) and wiped on every boot. Any unlisted file written under `/` or `/etc` disappears after reboot.
- **Swap:** compressed in-RAM swap enabled via `zramSwap`.
- **Encrypted Btrfs pool (`cryptroot` via LUKS2):**
  - `@nix` -> `/nix`: read-only Nix store, generations, and `/nix/tmp` (`nix-daemon` `TMPDIR` so builds do not fill the 2G `tmpfs` root).
  - `@persist` -> `/persist` (`neededForBoot = true`): allowlisted machine-local state declared in [`modules/impermanence.nix`](../modules/impermanence.nix) and service modules, plus `/persist/passwords/<user>`.
  - `@home` -> `/home`: persistent user home directories (dotfiles and user tools managed outside this repo via standalone Home Manager).
  - `@log` -> `/var/log` (`neededForBoot = true`): persistent system logs.
- **EFI System Partition (`/boot`):** `1G` FAT32 partition holding `systemd-boot` and kernels.

## Fresh installation

1. Build the installer ISO locally on `x86_64-linux` (or download the artifact from the manual `Build installer ISO` GitHub Actions workflow):

   ```bash
   nix build .#nixosConfigurations.iso.config.system.build.isoImage
   ```

2. Flash the ISO to a USB drive and boot the target machine:

   ```bash
   sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress oflag=sync
   ```

3. Connect to the network (for WiFi on MacBookAir6,2, `nmcli device wifi connect "<SSID>" --ask`).

4. Run the bundled install helper (replace `macbook-air` with `desktop` or `server` for other targets):

   ```bash
   sudo stableos-install macbook-air
   ```

   This reads `stableos.disk.device`, `stableos.user.name`, and `stableos.impermanence.persistPath` from the target host config, prints `lsblk` and prompts for confirmation before running `disko --mode destroy,format,mount` (which prompts for the LUKS2 passphrase), atomically creates `/mnt/persist/passwords/<user>` via `mkpasswd -m yescrypt`, and runs `nixos-install --no-root-passwd`.

5. Reboot, remove the USB drive, enter the LUKS passphrase, and sign into COSMIC.

6. Post-install setup:
   - Authenticate Tailscale: `sudo tailscale up`
   - Apply personal dotfiles and user packages via standalone Home Manager (`nateinaction/dotfiles`).

## Automated updates and rollback

1. **Renovate** opens PRs bumping `flake.lock` (on the pinned `nixos-YY.MM` branch) and GitHub Actions pins.

2. **NixOS release workflow (`.github/workflows/nixos-release.yaml`)** checks weekly for a new GA NixOS stable release (`YY.05` / `YY.11`, at least 3 days after release), updates `flake.nix` + `flake.lock`, opens a `feat(deps): upgrade NixOS to <version>` PR, and enables squash auto-merge once CI passes (`system.stateVersion` is intentionally left unchanged).

3. **GitHub Actions (`.github/workflows/ci.yaml`)** runs `lint`, `check` (`nix flake check --no-build --all-systems`, dynamic evaluation of all `nixosConfigurations`, and Renovate validation), and `build` (QEMU impermanence VM test). Passing PRs automerge to `main`, and `release` tags `vX.Y.Z` releases via `semantic-release`.

4. **Hosts** run `system.autoUpgrade` daily (`nixos-upgrade.timer`), pulling `github:nateinaction/stableOS#<host>` with `--refresh`, `operation = "boot"`, and `allowReboot = false`. Nix verifies `cache.nixos.org` ed25519 signatures and pinned SHA-256 hashes automatically.

5. To trigger an upgrade manually:

   ```bash
   sudo nixos-rebuild boot --flake github:nateinaction/stableOS#macbook-air --refresh
   ```

6. To roll back a misbehaving generation, pick the previous generation in the `systemd-boot` menu at boot, or run:

   ```bash
   sudo nixos-rebuild switch --rollback
   ```

## Required credentials

| Name | Where configured | Purpose |
| --- | --- | --- |
| `GITHUB_TOKEN` | Built-in GitHub Actions token | Tags GitHub releases (`contents: write` on `release`). |
| `NIXOS_RELEASE_TOKEN` | Repository Actions secret | Fine-grained PAT scoped to `nateinaction/stableOS` (`Contents: Read and write`, `Pull requests: Read and write`) so PRs opened by `nixos-release.yaml` trigger `pull_request` CI checks and auto-merge. |

## Where CI config lives

- [`.github/workflows/ci.yaml`](../.github/workflows/ci.yaml): `lint` (gitleaks + pre-commit), `check` (flake schema check, host/ISO evaluation, and Renovate validation), `build` (QEMU impermanence VM test), and `release` (`semantic-release`).
- [`.github/workflows/nixos-release.yaml`](../.github/workflows/nixos-release.yaml): weekly check for new GA NixOS stable releases (`YY.05` / `YY.11`) with auto-merging PRs.
- [`.github/workflows/pr-title.yaml`](../.github/workflows/pr-title.yaml): enforces conventional PR titles for squash merges.
- [`.github/workflows/iso.yml`](../.github/workflows/iso.yml): on-demand NixOS installer ISO build.
- [`.releaserc.json`](../.releaserc.json): semantic-release configuration (`v${version}` tags on `main`).
