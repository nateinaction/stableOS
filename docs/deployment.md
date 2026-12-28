# Deployment

## Target hosts

- `macbook-air`: Apple MacBookAir6,2 (`x86_64-linux`), `/dev/sda`, LUKS2 + Btrfs, `broadcom_sta`, `applesmc`, `mbpfan`, and SD card reader suspend/resume recovery.
- `desktop`: generic `x86_64-linux` desktop/laptop, `/dev/nvme0n1`, LUKS2 + Btrfs.
- `iso`: custom minimal NixOS installer ISO (`x86_64-linux`) with `disko`, `broadcom_sta`, NetworkManager, and `stableos-install`.

## Where state is stored

- **Ephemeral root (`/`):** mounted on `tmpfs` (`2G`) and wiped on every boot. Any unlisted file written under `/` or `/etc` disappears after reboot.
- **Encrypted Btrfs pool (`cryptroot` via LUKS2):**
  - `@nix` -> `/nix`: read-only Nix store and generations.
  - `@persist` -> `/persist` (`neededForBoot = true`): allowlisted machine-local state declared in [`modules/impermanence.nix`](../modules/impermanence.nix) plus `/persist/passwords/<user>`.
  - `@home` -> `/home`: persistent user home directories (dotfiles and user tools managed outside this repo via standalone Home Manager).
  - `@log` -> `/var/log` (`neededForBoot = true`): persistent system logs.
- **EFI System Partition (`/boot`):** `512M` FAT32 partition holding `systemd-boot` and kernels.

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

4. Run the bundled install helper (replace `macbook-air` with `desktop` if installing on generic hardware):

   ```bash
   sudo stableos-install macbook-air
   ```

   This runs `disko --mode destroy,format,mount` (prompting for the LUKS2 passphrase), creates `/mnt/persist/passwords/nate` via `mkpasswd -m yescrypt`, and runs `nixos-install --no-root-passwd`.

5. Reboot, remove the USB drive, enter the LUKS passphrase, and sign into COSMIC.

6. Post-install setup:
   - Authenticate Tailscale: `sudo tailscale up`
   - Apply personal dotfiles and user packages via standalone Home Manager (`nateinaction/dotfiles`).

## Automated updates and rollback

1. **Renovate** opens PRs bumping `flake.lock` and GitHub Actions pins.
2. **GitHub Actions (`.github/workflows/ci.yaml`)** runs `lint`, `eval`, and `vm-test`. Passing non-major PRs automerge to `main`, and `release` tags `vX.Y.Z` releases via `semantic-release`.
3. **Hosts** run `system.autoUpgrade` daily (`nixos-upgrade.timer`), pulling `github:nateinaction/stableOS#<host>` with `--refresh`, `operation = "boot"`, and `allowReboot = false`. Nix verifies `cache.nixos.org` ed25519 signatures and pinned SHA-256 hashes automatically.
4. To trigger an upgrade manually:

   ```bash
   sudo nixos-rebuild boot --flake github:nateinaction/stableOS#macbook-air --refresh
   ```

5. To roll back a misbehaving generation, pick the previous generation in the `systemd-boot` menu at boot, or run:

   ```bash
   sudo nixos-rebuild switch --rollback
   ```

## Required credentials

| Name | Where configured | Purpose |
| --- | --- | --- |
| `GITHUB_TOKEN` | Built-in GitHub Actions token | Tags GitHub releases (`contents: write` on `release`). |

## Where CI config lives

- [`.github/workflows/ci.yaml`](../.github/workflows/ci.yaml): `lint` (gitleaks + pre-commit), `eval` (host/ISO evaluation + Renovate validation), `vm-test` (QEMU impermanence test), and `release` (`semantic-release`).
- [`.github/workflows/pr-title.yaml`](../.github/workflows/pr-title.yaml): enforces conventional PR titles for squash merges.
- [`.github/workflows/iso.yml`](../.github/workflows/iso.yml): on-demand NixOS installer ISO build.
- [`.releaserc.json`](../.releaserc.json): semantic-release configuration (`v${version}` tags on `main`).
