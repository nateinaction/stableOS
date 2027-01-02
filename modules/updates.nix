{
  config,
  lib,
  ...
}:
let
  cfg = config.stableos.updates;
in
{
  options.stableos.updates = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable automatic staged NixOS upgrades and Nix garbage collection.";
    };

    flake = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Flake reference tracked by system.autoUpgrade. Must be set per host (left null in shared modules so downstream flakes do not accidentally upgrade from upstream).";
    };

    dates = lib.mkOption {
      type = lib.types.str;
      default = "daily";
      description = "systemd calendar schedule for staged OS upgrades.";
    };

    gcOptions = lib.mkOption {
      type = lib.types.str;
      default = "--delete-older-than 14d";
      description = "Arguments passed to automatic weekly Nix garbage collection.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && cfg.flake != null) {
      # Ref: ADR 0021 (Automated, verified NixOS updates)
      # Renovate updates flake.lock on main (gated by CI); hosts pull the latest
      # CI-verified commit and stage the new generation for the next reboot.
      system.autoUpgrade = {
        enable = true;
        inherit (cfg) flake dates;
        flags = [ "--refresh" ];
        operation = "boot";
        allowReboot = false;
      };
    })

    (lib.mkIf cfg.enable {
      nix.gc = {
        automatic = lib.mkDefault true;
        dates = lib.mkDefault "weekly";
        options = lib.mkDefault cfg.gcOptions;
      };
    })
  ];
}
