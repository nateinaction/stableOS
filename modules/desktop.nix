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
      description = "Enable the COSMIC desktop environment and workstation audio/peripheral stack.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0006 (COSMIC desktop), ADR 0020 (NixOS base)
    services = {
      desktopManager.cosmic.enable = true;
      displayManager.cosmic-greeter.enable = true;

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

    security.rtkit.enable = true;

    hardware = {
      bluetooth.enable = true;
      graphics.enable = true;
    };

    fonts = {
      enableDefaultPackages = true;
      packages = [
        pkgs.nerd-fonts.jetbrains-mono
      ];
    };
  };
}
