{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.stableos.desktop;
in
{
  options.stableos.desktop = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the KDE Plasma 6 desktop environment and workstation audio/peripheral stack.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0025 (KDE Plasma 6 desktop, supersedes ADR 0006), ADR 0017 (Alacritty), ADR 0020 (NixOS base)
    services = {
      desktopManager.plasma6.enable = true;
      displayManager.plasma-login-manager.enable = true;

      pulseaudio.enable = false;
      pipewire = {
        enable = true;
        alsa = {
          enable = true;
          support32Bit = true;
        };
        pulse.enable = true;
      };

      udisks2.enable = true;
      printing.enable = true;
      fwupd.enable = true;
    };

    # Keep KDE Plasma 6 minimal: omit the Akonadi/MariaDB PIM stack and optional
    # standalone KDE applications in favor of Home Manager, Flatpak, and core
    # OS choices (Alacritty, Helix, declarative Nix/Flatpak; ADRs 0014, 0017, 0022).
    programs.kde-pim.enable = false;

    environment.plasma6.excludePackages = with pkgs.kdePackages; [
      ark
      discover
      elisa
      ffmpegthumbs
      gwenview
      kate
      khelpcenter
      konsole
      krdp
      ktexteditor
      okular
      plasma-keyboard
      plasma-workspace-wallpapers
      qrca
      qtvirtualkeyboard
      union
    ];

    security.rtkit.enable = true;

    hardware = {
      bluetooth.enable = true;
      graphics.enable = true;
    };

    # Personal Nerd Fonts are managed by Home Manager (ADR 0023); keep the OS
    # layer limited to default system font coverage.
    fonts.enableDefaultPackages = true;

    environment.systemPackages = [
      pkgs.alacritty
      # Wayland CLI clipboard parity (wl-copy/wl-paste) for Helix and CLI tools
      # like gh; kept in the desktop layer rather than headless base/dotfiles.
      # Prefer the Rust implementation over C wl-clipboard (Principle 3).
      pkgs.wl-clipboard-rs
    ];

    # Persist desktop and laptop service state across ephemeral root boots.
    # /etc/cups is a NixOS-managed symlink; runtime printer state lives in /var/lib/cups.
    stableos.impermanence.extraDirectories = [
      "/var/lib/AccountsService"
      "/var/lib/bluetooth"
      "/var/lib/colord"
      "/var/lib/cups"
      "/var/lib/fwupd"
      {
        directory = "/var/lib/plasmalogin";
        user = "plasmalogin";
        group = "plasmalogin";
        mode = "0750";
      }
      "/var/lib/power-profiles-daemon"
      "/var/lib/systemd/backlight"
      "/var/lib/systemd/rfkill"
      "/var/lib/upower"
    ];
  };
}
