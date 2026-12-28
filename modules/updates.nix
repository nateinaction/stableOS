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
      description = "Enable automatic staged NixOS upgrades from this flake repository.";
    };

    flake = lib.mkOption {
      type = lib.types.str;
      default = "github:nateinaction/stableOS#${config.networking.hostName}";
      defaultText = lib.literalExpression ''"github:nateinaction/stableOS#''${config.networking.hostName}"'';
      description = "Flake reference tracked by system.autoUpgrade.";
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

  config = lib.mkIf cfg.enable {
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

    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = cfg.gcOptions;
    };
  };
}
