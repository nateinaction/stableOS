{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.stableos.impermanence;
in
{
  imports = [
    inputs.impermanence.nixosModules.impermanence
  ];

  options.stableos.impermanence = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Mount an ephemeral root filesystem and persist only allowlisted paths under persistPath.";
    };

    persistPath = lib.mkOption {
      type = lib.types.str;
      default = "/persist";
      description = "Persistent storage mountpoint backing allowlisted system state.";
    };

    extraDirectories = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.attrs);
      default = [ ];
      description = "Additional host-specific directories to persist across reboots.";
    };

    extraFiles = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.attrs);
      default = [ ];
      description = "Additional host-specific files to persist across reboots.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Ref: ADR 0020 (Build on NixOS with impermanence)
    # /home is persisted on its own Btrfs subvolume (@home); this allowlist
    # covers only machine-local state under /etc and /var that must survive
    # ephemeral root resets.
    environment.persistence.${cfg.persistPath} = {
      hideMounts = true;
      directories = [
        "/etc/NetworkManager/system-connections"
        "/etc/ssh"
        "/var/lib/AccountsService"
        "/var/lib/bluetooth"
        "/var/lib/colord"
        "/var/lib/flatpak"
        "/var/lib/nixos"
        "/var/lib/systemd/coredump"
        "/var/lib/systemd/timers"
        "/var/lib/tailscale"
      ]
      ++ cfg.extraDirectories;

      files = [
        "/etc/machine-id"
      ]
      ++ cfg.extraFiles;
    };
  };
}
