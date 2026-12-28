{
  inputs,
  lib,
  modulesPath,
  pkgs,
  ...
}:
let
  installScript = pkgs.writeShellApplication {
    name = "stableos-install";
    runtimeInputs = [
      inputs.disko.packages.${pkgs.stdenv.hostPlatform.system}.disko
      pkgs.coreutils
      pkgs.git
      pkgs.mkpasswd
      pkgs.nix
      pkgs.nixos-install-tools
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail

      host="''${1:-}"
      if [ -z "$host" ]; then
        echo "Usage: stableos-install <host> [flake-ref]" >&2
        echo "Example: stableos-install macbook-air github:nateinaction/stableOS" >&2
        exit 1
      fi
      flake="''${2:-github:nateinaction/stableOS}"

      user="$(nix eval --raw "$flake#nixosConfigurations.$host.config.stableos.user.name")"
      persist_path="$(nix eval --raw "$flake#nixosConfigurations.$host.config.stableos.impermanence.persistPath")"
      disk_device="$(nix eval --raw "$flake#nixosConfigurations.$host.config.stableos.disk.device")"

      echo "Target host:   $flake#$host"
      echo "Target disk:   $disk_device"
      echo "Primary user:  $user"
      echo "Persist mount: $persist_path"
      echo ""
      lsblk -o NAME,SIZE,MODEL,TRAN,PATH || true
      echo ""
      read -r -p "This will DESTROY all data on $disk_device. Type 'yes' to continue: " confirm
      if [ "$confirm" != "yes" ]; then
        echo "Aborted." >&2
        exit 1
      fi

      echo "Partitioning disk with disko for $flake#$host..."
      disko --mode destroy,format,mount --flake "$flake#$host"

      pw_dir="/mnt$persist_path/passwords"
      pw_file="$pw_dir/$user"
      pw_tmp="$pw_file.tmp"
      mkdir -p "$pw_dir"
      chmod 700 "$pw_dir"

      echo "Create initial login password for user '$user' on $pw_file:"
      pw1=""
      pw2=""
      while true; do
        read -r -s -p "Password: " pw1
        echo ""
        if [ -z "$pw1" ]; then
          echo "Password cannot be empty; please try again." >&2
          continue
        fi
        read -r -s -p "Confirm password: " pw2
        echo ""
        if [ "$pw1" != "$pw2" ]; then
          echo "Passwords do not match; please try again." >&2
          continue
        fi
        break
      done
      hash="$(printf '%s' "$pw1" | mkpasswd -m yescrypt --stdin)"
      unset pw1 pw2
      if [ -z "$hash" ]; then
        echo "Failed to generate password hash." >&2
        exit 1
      fi
      printf '%s\n' "$hash" > "$pw_tmp"
      chmod 600 "$pw_tmp"
      mv -f "$pw_tmp" "$pw_file"

      echo "Installing NixOS ($flake#$host)..."
      nixos-install --no-root-passwd --flake "$flake#$host"

      echo "Done. Reboot and remove the installer media."
    '';
  };
in
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
    ../../modules/hardware/macbook-air-6-2-boot.nix
  ];

  # Ship Broadcom WiFi and applesmc on the installer ISO so MacBookAir6,2
  # has working WiFi during installation.
  nixpkgs.config = {
    allowUnfreePredicate = pkg: lib.getName pkg == "broadcom-sta";
    allowInsecurePredicate = pkg: lib.getName pkg == "broadcom-sta";
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  networking = {
    # installation-cd-minimal enables user-controlled standalone wpa_supplicant,
    # which conflicts with NetworkManager. Disable userControlled instead of
    # networking.wireless.enable so NetworkManager keeps D-Bus wpa_supplicant.
    wireless.userControlled = lib.mkForce false;
    networkmanager.enable = true;
  };

  environment.systemPackages = [
    inputs.disko.packages.${pkgs.stdenv.hostPlatform.system}.disko
    installScript
    pkgs.btrfs-progs
    pkgs.cryptsetup
    pkgs.fish
    pkgs.git
    pkgs.helix
    pkgs.mkpasswd
    pkgs.parted
  ];

  isoImage.squashfsCompression = "zstd -Xcompression-level 6";
}
