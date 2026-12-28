{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.stableos.flatpak;
in
{
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  options.stableos.flatpak = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable declarative Flatpak sandboxing tier via nix-flatpak.";
    };

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "System-wide Flatpak app IDs installed declaratively from Flathub (opt-in per host; Firefox is managed natively via Home Manager per ADR 0022).";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0022 (Nix-native software delivery: opt-in sandboxed GUI tier)
    services.flatpak = {
      enable = true;
      inherit (cfg) packages;
      update.auto = {
        enable = true;
        onCalendar = "weekly";
      };
      # Allow per-user Flatpaks outside the system manifest without pruning them.
      uninstallUnmanaged = false;
    };

    stableos.impermanence.extraDirectories = [
      "/var/lib/flatpak"
    ];
  };
}
