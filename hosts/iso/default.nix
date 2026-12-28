{
  config,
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
      pkgs.nixos-install-tools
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

      echo "Partitioning disk with disko for $flake#$host..."
      disko --mode destroy,format,mount --flake "$flake#$host"

      echo "Create initial password hash for user 'nate' on /mnt/persist/passwords/nate:"
      mkdir -p /mnt/persist/passwords
      chmod 700 /mnt/persist/passwords
      mkpasswd -m yescrypt > /mnt/persist/passwords/nate
      chmod 600 /mnt/persist/passwords/nate

      echo "Installing NixOS ($flake#$host)..."
      nixos-install --no-root-passwd --flake "$flake#$host"

      echo "Done. Reboot and remove the installer media."
    '';
  };
in
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
  ];

  # Ship Broadcom WiFi and applesmc on the installer ISO so MacBookAir6,2
  # has working WiFi during installation.
  nixpkgs.config = {
    allowUnfreePredicate = pkg: lib.getName pkg == "broadcom-sta";
    allowInsecurePredicate = pkg: lib.getName pkg == "broadcom-sta";
  };

  boot = {
    extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
    kernelModules = [
      "applesmc"
      "wl"
    ];
    blacklistedKernelModules = [
      "b43"
      "bcma"
      "brcmsmac"
      "ssb"
    ];
    kernelParams = [ "usbcore.quirks=05ac:8406:k" ];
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
