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
        echo "Usage: stableos-install <host> [flake-ref] [user]" >&2
        echo "Example: stableos-install macbook-air github:nateinaction/stableOS" >&2
        exit 1
      fi
      flake="''${2:-github:nateinaction/stableOS}"

      user="''${3:-$(nix eval --raw "$flake#nixosConfigurations.$host.config.stableos.user.name")}"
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

      echo "Create initial password hash for user '$user' on $pw_file:"
      hash=""
      while [ -z "$hash" ]; do
        hash="$(mkpasswd -m yescrypt)"
        if [ -z "$hash" ]; then
          echo "Password hash was empty; please try again." >&2
        fi
      done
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
    wireless.enable = lib.mkForce false;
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
